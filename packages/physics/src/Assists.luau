--!strict
--!native
--!optimize 2

export type AssistsTune = {
	absEnabled: boolean,
	absSlipThreshold: number,
	absMinBrakeScale: number,
	tcsEnabled: boolean,
	tcsSlipThreshold: number,
	tcsMinTorqueScale: number,
	escEnabled: boolean,
	escMinSpeedMs: number,
	escUndersteerGradient: number,
	escYawRateThresholdRadSec: number,
	escMaxBrakeTorqueNm: number,
	escThrottleCut: number,
	launchControlEnabled: boolean,
	launchRpm: number,
	launchMaxSpeedMs: number,
	launchTargetSlip: number,
}

export type AssistsInput = {
	speedMs: number,
	forwardSpeedMs: number,
	yawRateRadSec: number,
	steerAngleRad: number,
	wheelbaseMeters: number,
	throttleInput: number,
	brakeInput: number,
	gear: number,
	absOverrideEnabled: boolean?,
	tcsOverrideEnabled: boolean?,
	escOverrideEnabled: boolean?,
	cornerCount: number,
	cornerGrounded: { boolean },
	cornerIsFront: { boolean },
	cornerIsLeft: { boolean },
	cornerDriven: { boolean },
	cornerSlipRatio: { number },
}

export type AssistsOutput = {
	absActive: boolean,
	tcsActive: boolean,
	escActive: boolean,
	launchActive: boolean,
	throttleScale: number,
	cornerBrakeScale: { number },
	cornerEscBrakeNm: { number },
}

local DEEP_SLIP_MIN_SCALE = 0.05
local DEEP_SLIP_ATTENUATION = 0.65
local LAUNCH_KNEE_SCALE = 0.45

local Assists = {}

-- Linear cut down to kneeScale, then smooth hyperbolic attenuation in deep slip
-- so a tire past the Pacejka peak (where reaction torque drops) can always recover.
local function computeSlipScale(
	slip: number,
	threshold: number,
	gain: number,
	kneeScale: number
): number
	local excess = (slip - threshold) / 0.5
	local linear = 1 - excess * gain
	if linear >= kneeScale then
		return math.clamp(linear, kneeScale, 1)
	end
	local deep = kneeScale - linear
	return math.max(DEEP_SLIP_MIN_SCALE, kneeScale / (1 + DEEP_SLIP_ATTENUATION * deep))
end

function Assists.createOutput(cornerCount: number): AssistsOutput
	local n = math.max(cornerCount, 4)
	local brakeScale = table.create(n, 1)
	local escBrake = table.create(n, 0)
	return {
		absActive = false,
		tcsActive = false,
		escActive = false,
		launchActive = false,
		throttleScale = 1,
		cornerBrakeScale = brakeScale,
		cornerEscBrakeNm = escBrake,
	}
end

function Assists.evaluateInto(tune: AssistsTune, input: AssistsInput, out: AssistsOutput)
	local count = input.cornerCount
	local absOn = if input.absOverrideEnabled ~= nil
		then input.absOverrideEnabled
		else tune.absEnabled
	local tcsOn = if input.tcsOverrideEnabled ~= nil
		then input.tcsOverrideEnabled
		else tune.tcsEnabled
	local escOn = if input.escOverrideEnabled ~= nil
		then input.escOverrideEnabled
		else tune.escEnabled

	local absActive = false
	local tcsActive = false
	local escActive = false
	local launchActive = false
	local throttleScale = 1

	local maxDrivenSlip = 0
	local absThresh = math.max(tune.absSlipThreshold, 0.03)
	local absMinScale = math.clamp(tune.absMinBrakeScale, 0.05, 1)

	for i = 1, count do
		out.cornerBrakeScale[i] = 1
		out.cornerEscBrakeNm[i] = 0
		if not input.cornerGrounded[i] then
			continue
		end
		local slip = input.cornerSlipRatio[i]
		if absOn and input.brakeInput > 0.05 and input.speedMs > 2.0 and slip < -absThresh then
			local excess = (-slip - absThresh) / math.max(absThresh * 1.5, 0.12)
			out.cornerBrakeScale[i] = math.clamp(1 - excess * 0.85, absMinScale, 1)
			absActive = true
		end
		if input.cornerDriven[i] and slip > maxDrivenSlip then
			maxDrivenSlip = slip
		end
	end

	if
		tune.launchControlEnabled
		and input.gear == 1
		and input.throttleInput > 0.75
		and input.brakeInput < 0.1
		and input.speedMs <= math.max(tune.launchMaxSpeedMs, 1)
	then
		launchActive = true
		local launchThresh = math.max(tune.launchTargetSlip, 0.04)
		if maxDrivenSlip > launchThresh then
			throttleScale = math.min(
				throttleScale,
				computeSlipScale(maxDrivenSlip, launchThresh, 0.65, LAUNCH_KNEE_SCALE)
			)
			tcsActive = true
		end
	elseif tcsOn and input.throttleInput > 0.05 then
		local tcsThresh = math.max(tune.tcsSlipThreshold, 0.03)
		local tcsMin = math.clamp(tune.tcsMinTorqueScale, DEEP_SLIP_MIN_SCALE, 1)
		if maxDrivenSlip > tcsThresh then
			throttleScale =
				math.min(throttleScale, computeSlipScale(maxDrivenSlip, tcsThresh, 0.75, tcsMin))
			tcsActive = true
		end
	end

	if
		escOn
		and input.speedMs >= math.max(tune.escMinSpeedMs, 2)
		and math.abs(input.forwardSpeedMs) > 2
		and input.wheelbaseMeters > 0.5
	then
		local v = input.forwardSpeedMs
		local kus = math.max(tune.escUndersteerGradient, 0)
		local targetYaw = (v * math.tan(input.steerAngleRad))
			/ (input.wheelbaseMeters * (1 + kus * v * v))
		local yawError = input.yawRateRadSec - targetYaw
		local yawThresh = math.max(tune.escYawRateThresholdRadSec, 0.05)
		local absErr = math.abs(yawError)
		if absErr > yawThresh then
			local severity = math.clamp((absErr - yawThresh) / math.max(yawThresh, 0.1), 0, 1)
			local isUndersteer = (input.yawRateRadSec * targetYaw >= 0)
				and (math.abs(input.yawRateRadSec) < math.abs(targetYaw))
			if not isUndersteer or input.brakeInput <= 0.25 then
				local escBrakeNm = math.max(tune.escMaxBrakeTorqueNm, 0) * severity
				local targetFront = not isUndersteer
				local brakeLeft = if isUndersteer then targetYaw < 0 else yawError > 0
				for i = 1, count do
					if
						input.cornerGrounded[i]
						and input.cornerIsFront[i] == targetFront
						and input.cornerIsLeft[i] == brakeLeft
					then
						out.cornerEscBrakeNm[i] = escBrakeNm
					end
				end
			end
			throttleScale *= (1 - math.clamp(tune.escThrottleCut, 0, 1) * severity)
			escActive = true
		end
	end

	out.absActive = absActive
	out.tcsActive = tcsActive
	out.escActive = escActive
	out.launchActive = launchActive
	out.throttleScale = math.clamp(throttleScale, 0, 1)
end

return table.freeze(Assists)
