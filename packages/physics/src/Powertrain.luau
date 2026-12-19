--!strict
--!native
--!optimize 2

local ForcedInduction = require("./ForcedInduction")
local PowertrainShift = require("./PowertrainShift")
local PowertrainTypes = require("./PowertrainTypes")

export type BasicPowertrainTune = PowertrainTypes.BasicPowertrainTune
export type PowertrainState = PowertrainTypes.PowertrainState
export type PowertrainInput = PowertrainTypes.PowertrainInput
export type PowertrainOutput = PowertrainTypes.PowertrainOutput
export type TransmissionMode = PowertrainTypes.TransmissionMode

local MAX_EXP_ARG = 50
local SUBSTEP_SEC = 1 / 120
local MAX_SUBSTEPS = 120
-- Matches ABS release rate (CornerTractionStep.luau): immediate cut, smooth recovery.
local ASSIST_RECOVERY_RATE = 10

local Powertrain = {}

local function makeOutput(): PowertrainOutput
	return {
		wheelDriveTorqueNm = 0,
		serviceBrakeTorqueNm = 0,
		pBrakeTorqueNm = 0,
		engineBrakeTorqueNm = 0,
		aeroDragN = 0,
		engineTorqueNm = 0,
		rpm = 0,
		gear = 0,
		shifting = false,
		throttleOut = 0,
		brakeOut = 0,
		currentRatio = 0,
		boostBar = 0,
	}
end

function Powertrain.evaluateTorqueNm(tune: BasicPowertrainTune, rpm: number): number
	if rpm > tune.redlineRpm or rpm < 0 then
		return 0
	end
	if rpm <= tune.idleRpm then
		return math.max(tune.idleTorqueNm, 0)
	end
	if rpm <= tune.peakTorqueRpm then
		local span = math.max(tune.peakTorqueRpm - tune.idleRpm, 1)
		local u = math.clamp((rpm - tune.idleRpm) / span, 0, 1)
		local oneMinusU = 1 - u
		return math.max(
			tune.peakTorqueNm - (tune.peakTorqueNm - tune.idleTorqueNm) * oneMinusU * oneMinusU,
			0
		)
	end
	local span = math.max(tune.redlineRpm - tune.peakTorqueRpm, 1)
	local u = math.clamp((rpm - tune.peakTorqueRpm) / span, 0, 1)
	return math.max(tune.peakTorqueNm - (tune.peakTorqueNm - tune.redlineTorqueNm) * u * u, 0)
end

function Powertrain.createState(tune: BasicPowertrainTune): PowertrainState
	local ratio1 = tune.gearRatios[1] or 0
	return {
		rpm = tune.idleRpm,
		gear = 1,
		shifting = false,
		shiftTimer = 0,
		shiftTargetGear = 1,
		throttleSmoothed = 0,
		brakeSmoothed = 0,
		throttleOut = 0,
		brakeOut = 0,
		revLimiting = false,
		torqueNm = tune.idleTorqueNm,
		currentRatio = ratio1,
		clutchEngage = 0,
		forcedInduction = ForcedInduction.createState(),
	}
end

function Powertrain.resetState(state: PowertrainState, tune: BasicPowertrainTune)
	state.rpm = tune.idleRpm
	state.gear = 1
	state.shifting = false
	state.shiftTimer = 0
	state.shiftTargetGear = 1
	state.throttleSmoothed = 0
	state.brakeSmoothed = 0
	state.throttleOut = 0
	state.brakeOut = 0
	state.revLimiting = false
	state.torqueNm = tune.idleTorqueNm
	state.currentRatio = tune.gearRatios[1] or 0
	state.clutchEngage = 0
	ForcedInduction.resetState(state.forcedInduction)
end

function Powertrain.computeAeroDragN(tune: BasicPowertrainTune, forwardSpeedMs: number): number
	return -math.max(tune.aeroDragFactor, 0) * forwardSpeedMs * math.abs(forwardSpeedMs)
end

function Powertrain.step(
	state: PowertrainState,
	tune: BasicPowertrainTune,
	input: PowertrainInput,
	dt: number,
	out: PowertrainOutput?
): PowertrainOutput
	local result = out or makeOutput()
	local rawT = math.clamp(input.rawThrottle, 0, 1)
	local rawB = math.clamp(input.rawBrake, 0, 1)
	local mode = input.transMode
	local isDct = mode == "DCT"
	local isAutoLike = if mode ~= nil then (mode == "Auto" or mode == "DCT") else input.autoMode
	local extScale = if input.torqueMultiplier ~= nil
		then math.clamp(input.torqueMultiplier, 0, 2)
		else 1
	local cutTarget = math.min(extScale, 1)
	local boostExt = math.max(extScale, 1)

	local prevPedal = if isAutoLike and state.gear == -1
		then state.brakeSmoothed
		else state.throttleSmoothed
	local wasBlocked = state.shifting or state.revLimiting or state.gear == 0 or not input.isOn
	local assistScale = 1
	if not wasBlocked and prevPedal > 1e-4 and state.throttleOut > 0 then
		assistScale = math.clamp(state.throttleOut / prevPedal, 0, 1)
	end
	if cutTarget < assistScale then
		assistScale = cutTarget
	end

	local safeDt = if dt > 0 and dt < math.huge then dt else 0
	local count = if safeDt > 0
		then math.clamp(math.ceil(safeDt / SUBSTEP_SEC - 1e-6), 1, MAX_SUBSTEPS)
		else 1
	local step = safeDt / count
	local recovAlpha = 1 - math.exp(-math.clamp(ASSIST_RECOVERY_RATE * step, 0, MAX_EXP_ARG))
	local rpmAlpha = 1
		- math.exp(-math.clamp(math.max(tune.rpmResponseRate, 0) * step, 0, MAX_EXP_ARG))
	local dctRetention = if isDct then math.clamp(tune.dctTorqueRetention or 0.35, 0, 1) else 0
	local eff = math.clamp(tune.drivetrainEfficiency, 0, 1)
	local maxBrake = math.max(tune.maxBrakeTorqueNm, 0)
	local maxPBrake = math.max(tune.maxPBrakeTorqueNm, 0)
	local engBrakeMax = math.max(tune.engineBrakeTorqueNm, 0)
	local safeRedline = math.max(tune.redlineRpm, 1)
	local clutchSpd = math.max(tune.clutchEngageSpeedMs, 0.1)
	local revBounce = math.max(tune.revBounceRpm, 1)
	local absFwd = math.abs(input.forwardSpeedMs)
	local absWheel = math.abs(input.driveWheelAvgRadSec)
	local launchCap = if input.launchRpm ~= nil
		then math.clamp(input.launchRpm, tune.idleRpm, tune.redlineRpm)
		else 0
	local sumDrive, sumBrake, sumPBrake, sumEngBrake = 0, 0, 0, 0
	local lastThrottle, lastBrake, lastRatio, lastEngTorque = 0, 0, 0, 0

	for sub = 1, count do
		state.throttleSmoothed = PowertrainShift.smoothAxis(
			state.throttleSmoothed,
			rawT,
			tune.throttleRiseRate,
			tune.throttleFallRate,
			step
		)
		state.brakeSmoothed = PowertrainShift.smoothAxis(
			state.brakeSmoothed,
			rawB,
			tune.brakeRiseRate,
			tune.brakeFallRate,
			step
		)

		local rawThrottleCmd, brakeCmd = PowertrainShift.stepGearbox(
			state,
			tune,
			input,
			isAutoLike,
			isDct,
			rawT,
			rawB,
			step,
			sub == 1
		)
		local throttleCmd, gearRatio, revLimited = PowertrainShift.resolveLimits(
			state,
			tune,
			input,
			rawThrottleCmd,
			dctRetention,
			revBounce
		)

		if cutTarget > assistScale then
			assistScale += (cutTarget - assistScale) * recovAlpha
		end
		local activeScale = if state.shifting
				or state.revLimiting
				or revLimited
				or not input.isOn
			then 1
			else assistScale
		local effThrottle = throttleCmd * activeScale
		state.throttleOut = effThrottle
		state.brakeOut = brakeCmd

		local inNeutral = state.gear == 0
		local clutchBlocked = inNeutral
			or (state.shifting and not isDct)
			or input.clutchHeld
			or not input.isOn
		local clutchEngage = if clutchBlocked then 0 else math.clamp(absFwd / clutchSpd, 0.25, 1)
		state.clutchEngage = clutchEngage

		local targetRpm = PowertrainShift.computeTargetRpm(
			state,
			tune,
			input,
			throttleCmd,
			gearRatio,
			clutchEngage,
			absFwd,
			absWheel,
			launchCap
		)
		state.rpm += (targetRpm - state.rpm) * rpmAlpha

		local boostMult = 1
		if tune.forcedInduction ~= nil then
			boostMult = ForcedInduction.step(
				state.forcedInduction,
				tune.forcedInduction,
				state.rpm,
				throttleCmd,
				input.isOn,
				step,
				tune.redlineRpm
			)
		else
			ForcedInduction.resetState(state.forcedInduction)
		end

		local engineTorqueNm = if input.isOn
			then Powertrain.evaluateTorqueNm(tune, state.rpm) * boostMult
			else 0
		state.torqueNm = engineTorqueNm

		local shiftTorqueMult = if state.shifting then dctRetention else 1
		local canDrive = not inNeutral
			and not input.clutchHeld
			and input.isOn
			and (not state.shifting or isDct)
		if canDrive then
			sumDrive += engineTorqueNm * effThrottle * boostExt * shiftTorqueMult * gearRatio * tune.finalDrive * eff
		end
		sumBrake += brakeCmd * maxBrake
		if input.pBrake then
			sumPBrake += maxPBrake
		end
		if
			not inNeutral
			and not state.shifting
			and not input.clutchHeld
			and input.isOn
			and throttleCmd < 0.05
		then
			sumEngBrake += engBrakeMax * (state.rpm / safeRedline)
		end
		lastThrottle, lastBrake, lastRatio, lastEngTorque =
			effThrottle, brakeCmd, gearRatio, engineTorqueNm
	end

	local invCount = 1 / count
	result.wheelDriveTorqueNm = sumDrive * invCount
	result.serviceBrakeTorqueNm = sumBrake * invCount
	result.pBrakeTorqueNm = sumPBrake * invCount
	result.engineBrakeTorqueNm = sumEngBrake * invCount
	result.aeroDragN = Powertrain.computeAeroDragN(tune, input.forwardSpeedMs)
	result.engineTorqueNm = lastEngTorque
	result.rpm = state.rpm
	result.gear = state.gear
	result.shifting = state.shifting
	result.throttleOut = lastThrottle
	result.brakeOut = lastBrake
	result.currentRatio = lastRatio
	result.boostBar = state.forcedInduction.boostBar
	return result
end

return table.freeze(Powertrain)
