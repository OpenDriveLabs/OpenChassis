--!strict
--!native
--!optimize 2

-- Pure SI GTA-style gamepad/keyboard steering assist with speed-sensitive max angle,
-- oversteer counter-steer yaw/sideslip stabilization, pneumatic-trail Mz feedback,
-- and FPS-invariant exponential smoothing.
-- Sign convention: +steer = right turn (+X), +yawRate = turning right, +vRight = sliding right.
-- References: docs/research/06-steering/01-geometry-and-power-steering.md,
--             docs/research/04-tires/13-self-aligning-torque-and-feedback.md.

export type SteeringAssistTune = {
	wheelbaseM: number,
	maxLockDeg: number,
	minSteerDeg: number,
	targetLateralAccelG: number,
	peakSlipAngleDeg: number,
	slipAllowanceGain: number,
	understeerGradientRadPerG: number,
	inputExponent: number,
	turnInRatePerSec: number,
	returnRatePerSec: number,
	satReturnBoostPerSec: number,
	counterSteerBetaGain: number,
	counterSteerYawGain: number,
	betaThresholdDeg: number,
	yawThresholdRadSec: number,
	maxCounterSteerDeg: number,
	minAssistSpeedMs: number,
	mechanicalTrailM: number,
	scrubRadiusM: number,
	trailPeakM: number,
	trailB: number,
	trailC: number,
	trailE: number,
	ffbPeakTorqueNm: number,
}

export type SteeringAssistState = {
	steerAngleRad: number,
}

export type SteeringAssistInput = {
	rawSteerInput: number,
	vForwardMs: number,
	vRightMs: number,
	yawRateRadSec: number,
	frontSlipAngleRad: number,
	frontLateralForceN: number,
	frontLeftFxN: number?,
	frontRightFxN: number?,
	isKeyboard: boolean?,
}

export type SteeringAssistOutput = {
	steerAngleRad: number,
	targetSteerRad: number,
	speedMaxSteerRad: number,
	counterSteerRad: number,
	sideslipAngleRad: number,
	pneumaticTrailM: number,
	aligningTorqueNm: number,
	kingpinTorqueNm: number,
	ffbNormalized: number,
	gripWarning: number,
}

local GRAVITY_MS2 = 9.80665
local MAX_EXP_ARG = 50.0
local EPSILON = 1e-6

local function makePreset(
	minSteerDeg: number,
	targetAyG: number,
	peakSlipDeg: number,
	slipGain: number,
	exponent: number,
	turnInRate: number,
	returnRate: number,
	satBoost: number,
	betaGain: number,
	yawGain: number,
	betaThreshDeg: number,
	yawThresh: number,
	maxCsDeg: number
): SteeringAssistTune
	return table.freeze({
		wheelbaseM = 2.70,
		maxLockDeg = 35.0,
		minSteerDeg = minSteerDeg,
		targetLateralAccelG = targetAyG,
		peakSlipAngleDeg = peakSlipDeg,
		slipAllowanceGain = slipGain,
		understeerGradientRadPerG = 0.0146,
		inputExponent = exponent,
		turnInRatePerSec = turnInRate,
		returnRatePerSec = returnRate,
		satReturnBoostPerSec = satBoost,
		counterSteerBetaGain = betaGain,
		counterSteerYawGain = yawGain,
		betaThresholdDeg = betaThreshDeg,
		yawThresholdRadSec = yawThresh,
		maxCounterSteerDeg = maxCsDeg,
		minAssistSpeedMs = 4.0,
		mechanicalTrailM = 0.020,
		scrubRadiusM = 0.015,
		trailPeakM = 0.038,
		trailB = 10.5,
		trailC = 1.25,
		trailE = -0.5,
		ffbPeakTorqueNm = 160.0,
	})
end

local PRESETS: { [string]: SteeringAssistTune } = table.freeze({
	Gamepad = makePreset(1.5, 0.95, 8.0, 1.0, 1.5, 7.5, 10.0, 6.0, 0.85, 0.25, 2.5, 0.08, 30.0),
	Keyboard = makePreset(1.5, 0.90, 7.5, 0.95, 1.0, 5.5, 9.0, 5.5, 0.95, 0.30, 2.0, 0.07, 32.0),
	DirectSim = makePreset(35.0, 2.50, 10.0, 1.0, 1.0, 18.0, 14.0, 4.0, 0.0, 0.0, 5.0, 0.25, 0.0),
})

local SteeringAssist = {}
SteeringAssist.PRESETS = PRESETS

local function finiteOr(value: number, fallback: number): number
	if value - value ~= 0 then
		return fallback
	end
	return value
end

function SteeringAssist.createState(): SteeringAssistState
	return { steerAngleRad = 0 }
end

function SteeringAssist.resetState(state: SteeringAssistState)
	state.steerAngleRad = 0
end

function SteeringAssist.createOutput(): SteeringAssistOutput
	return {
		steerAngleRad = 0,
		targetSteerRad = 0,
		speedMaxSteerRad = math.rad(35),
		counterSteerRad = 0,
		sideslipAngleRad = 0,
		pneumaticTrailM = 0,
		aligningTorqueNm = 0,
		kingpinTorqueNm = 0,
		ffbNormalized = 0,
		gripWarning = 0,
	}
end

-- Speed-sensitive road-wheel angle limit: atan(L * a_y_target / V^2) + alpha_peak * k.
function SteeringAssist.computeSpeedMaxSteerRad(tune: SteeringAssistTune, speedMs: number): number
	local maxLockRad = math.rad(math.max(finiteOr(tune.maxLockDeg, 35), 0))
	local minSteerRad =
		math.clamp(math.rad(math.max(finiteOr(tune.minSteerDeg, 1.5), 0)), 0, maxLockRad)
	local speed = math.abs(finiteOr(speedMs, 0))
	if speed < 0.25 then
		return maxLockRad
	end
	local wheelbase = math.max(finiteOr(tune.wheelbaseM, 2.7), 0.5)
	local targetAy = math.max(finiteOr(tune.targetLateralAccelG, 0.95), 0.1) * GRAVITY_MS2
	local geomRad = math.atan((wheelbase * targetAy) / (speed * speed))
	local slipRad = math.rad(math.max(finiteOr(tune.peakSlipAngleDeg, 8), 0))
		* math.max(finiteOr(tune.slipAllowanceGain, 1), 0)
	return math.clamp(geomRad + slipRad, minSteerRad, maxLockRad)
end

-- Pacejka pneumatic trail t_p(alpha): peaks at alpha = 0, drops sharply before Fy peak.
function SteeringAssist.computePneumaticTrailM(
	tune: SteeringAssistTune,
	slipAngleRad: number
): number
	local alpha = math.clamp(finiteOr(slipAngleRad, 0), -1.4, 1.4)
	local dtPeak = math.max(finiteOr(tune.trailPeakM, 0.038), 0)
	local bt, ct =
		math.max(finiteOr(tune.trailB, 10.5), 0), math.max(finiteOr(tune.trailC, 1.25), 0)
	local et = math.min(finiteOr(tune.trailE, -0.5), 1.0)
	local bx = bt * alpha
	return dtPeak * math.cos(ct * math.atan(bx - et * (bx - math.atan(bx)))) * math.cos(alpha)
end

-- Stationary parking / bore torque: (2/3) * mu * Fz * R_patch.
function SteeringAssist.computeStaticBoreTorqueNm(
	mu: number,
	normalLoadN: number,
	patchRadiusM: number
): number
	return (2 / 3)
		* math.max(finiteOr(mu, 0), 0)
		* math.max(finiteOr(normalLoadN, 0), 0)
		* math.max(finiteOr(patchRadiusM, 0), 0)
end

-- Zero-allocation per-step steering assist & self-aligning feedback solver.
-- Uses exact exponential smoothing (1 - exp(-rate * dt)) for FPS invariance.
function SteeringAssist.stepInto(
	state: SteeringAssistState,
	tune: SteeringAssistTune,
	input: SteeringAssistInput,
	dt: number,
	out: SteeringAssistOutput
)
	local maxLockRad = math.rad(math.max(finiteOr(tune.maxLockDeg, 35), 0))
	local currentSteer = math.clamp(finiteOr(state.steerAngleRad, 0), -maxLockRad, maxLockRad)
	local rawInput = math.clamp(finiteOr(input.rawSteerInput, 0), -1, 1)
	local vFwd, vRight = finiteOr(input.vForwardMs, 0), finiteOr(input.vRightMs, 0)
	local yawRate = finiteOr(input.yawRateRadSec, 0)
	local speed = math.sqrt(vFwd * vFwd + vRight * vRight)

	local expVal = if input.isKeyboard == true
		then 1.0
		else math.max(finiteOr(tune.inputExponent, 1.5), 0.25)
	local shapedInput = if rawInput >= 0 then (rawInput ^ expVal) else -((-rawInput) ^ expVal)
	local speedMaxRad = SteeringAssist.computeSpeedMaxSteerRad(tune, speed)
	local driverSteerRad = shapedInput * speedMaxRad

	local sideslipRad = if vFwd > 0.5 then math.atan2(vRight, vFwd) else 0
	local counterSteerRad = 0
	if vFwd >= math.max(finiteOr(tune.minAssistSpeedMs, 4), 0.5) then
		local betaThresh = math.rad(math.max(finiteOr(tune.betaThresholdDeg, 2.5), 0))
		local betaGain = math.max(finiteOr(tune.counterSteerBetaGain, 0), 0)
		local excessBeta = math.max(math.abs(sideslipRad) - betaThresh, 0)
		local betaTerm = if sideslipRad >= 0 then betaGain * excessBeta else -betaGain * excessBeta

		local wheelbase = math.max(finiteOr(tune.wheelbaseM, 2.7), 0.5)
		local kUs = math.max(finiteOr(tune.understeerGradientRadPerG, 0), 0)
		local denom = wheelbase * (1 + (kUs * vFwd * vFwd) / (GRAVITY_MS2 * wheelbase))
		local refYaw = (vFwd * math.tan(driverSteerRad)) / math.max(denom, 0.25)
		local yawTerm = 0
		if (yawRate * refYaw < 0) or (math.abs(yawRate) > math.abs(refYaw)) then
			local yawExcess = yawRate - refYaw
			local trimmed = math.max(
				math.abs(yawExcess) - math.max(finiteOr(tune.yawThresholdRadSec, 0.08), 0),
				0
			)
			local yawGain = math.max(finiteOr(tune.counterSteerYawGain, 0), 0)
			yawTerm = if yawExcess > 0 then -yawGain * trimmed else yawGain * trimmed
		end

		local maxCsRad = math.rad(math.max(finiteOr(tune.maxCounterSteerDeg, 30), 0))
		counterSteerRad = math.clamp(betaTerm + yawTerm, -maxCsRad, maxCsRad)
	end
	local targetSteerRad = math.clamp(driverSteerRad + counterSteerRad, -maxLockRad, maxLockRad)

	local frontSlip, frontFy =
		finiteOr(input.frontSlipAngleRad, 0), finiteOr(input.frontLateralForceN, 0)
	local fxLeft = finiteOr(if input.frontLeftFxN ~= nil then input.frontLeftFxN else 0, 0)
	local fxRight = finiteOr(if input.frontRightFxN ~= nil then input.frontRightFxN else 0, 0)
	local trailM = SteeringAssist.computePneumaticTrailM(tune, frontSlip)
	local mechTrail = math.max(finiteOr(tune.mechanicalTrailM, 0.02), 0)
	local aligningTorque = -trailM * frontFy
	local kingpinTorque = -(mechTrail + trailM) * frontFy
		+ finiteOr(tune.scrubRadiusM, 0.015) * (fxLeft - fxRight)
	local ffbNorm =
		math.clamp(kingpinTorque / math.max(finiteOr(tune.ffbPeakTorqueNm, 160), 1), -1, 1)
	local trailLoss =
		math.clamp(1 - trailM / math.max(finiteOr(tune.trailPeakM, 0.038), EPSILON), 0, 1)
	local gripWarning = trailLoss * math.clamp((math.abs(frontSlip) - 0.04) / 0.10, 0, 1)

	local safeDt = finiteOr(dt, 0)
	local nextSteer = currentSteer
	if safeDt > 0 then
		local returning = math.abs(targetSteerRad) < math.abs(currentSteer)
			or (targetSteerRad * currentSteer < 0)
		local satBoost = math.max(finiteOr(tune.satReturnBoostPerSec, 0), 0) * math.abs(ffbNorm)
		local rate = if returning
			then math.max(finiteOr(tune.returnRatePerSec, 10), 0) + satBoost
			else math.max(finiteOr(tune.turnInRatePerSec, 7.5), 0)
		local alpha = 1 - math.exp(-math.clamp(rate * safeDt, 0, MAX_EXP_ARG))
		nextSteer = math.clamp(
			currentSteer + (targetSteerRad - currentSteer) * alpha,
			-maxLockRad,
			maxLockRad
		)
	end
	state.steerAngleRad = nextSteer

	out.steerAngleRad, out.targetSteerRad = nextSteer, targetSteerRad
	out.speedMaxSteerRad, out.counterSteerRad, out.sideslipAngleRad =
		speedMaxRad, counterSteerRad, sideslipRad
	out.pneumaticTrailM, out.aligningTorqueNm, out.kingpinTorqueNm =
		trailM, aligningTorque, kingpinTorque
	out.ffbNormalized, out.gripWarning = ffbNorm, gripWarning
end

return table.freeze(SteeringAssist)
