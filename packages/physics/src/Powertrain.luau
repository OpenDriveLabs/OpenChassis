--!strict
--!native
--!optimize 2

local ForcedInduction = require("./ForcedInduction")
local PowertrainShift = require("./PowertrainShift")
local PowertrainTypes = require("./PowertrainTypes")
local Units = require("./Units")

export type BasicPowertrainTune = PowertrainTypes.BasicPowertrainTune
export type PowertrainState = PowertrainTypes.PowertrainState
export type PowertrainInput = PowertrainTypes.PowertrainInput
export type PowertrainOutput = PowertrainTypes.PowertrainOutput
export type TransmissionMode = PowertrainTypes.TransmissionMode

local MAX_EXP_ARG = 50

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

	state.throttleSmoothed = PowertrainShift.smoothAxis(
		state.throttleSmoothed,
		rawT,
		tune.throttleRiseRate,
		tune.throttleFallRate,
		dt
	)
	state.brakeSmoothed = PowertrainShift.smoothAxis(
		state.brakeSmoothed,
		rawB,
		tune.brakeRiseRate,
		tune.brakeFallRate,
		dt
	)

	local mode = input.transMode
	local isDct = mode == "DCT"
	local isAutoLike = if mode ~= nil then (mode == "Auto" or mode == "DCT") else input.autoMode

	local throttleCmd, brakeCmd =
		PowertrainShift.stepGearbox(state, tune, input, isAutoLike, isDct, rawT, rawB, dt)

	local gearRatio = if state.gear == -1
		then -math.max(tune.reverseRatio, 0)
		elseif state.gear >= 1 then (tune.gearRatios[state.gear] or 0)
		else 0
	state.currentRatio = gearRatio

	local dctRetention = if isDct then math.clamp(tune.dctTorqueRetention or 0.35, 0, 1) else 0
	if not input.isOn then
		state.revLimiting = false
		throttleCmd = 0
	else
		if state.rpm >= tune.redlineRpm then
			state.revLimiting = true
		elseif state.rpm < tune.redlineRpm - math.max(tune.revBounceRpm, 1) then
			state.revLimiting = false
		end
		if state.shifting then
			throttleCmd *= dctRetention
		end
		if state.revLimiting then
			throttleCmd = 0
		end
		if
			state.gear == -1
			and tune.reverseSpeedLimitMs > 0
			and -input.forwardSpeedMs >= tune.reverseSpeedLimitMs
		then
			throttleCmd = 0
		end
	end

	local extScale = if input.torqueMultiplier ~= nil
		then math.clamp(input.torqueMultiplier, 0, 2)
		else 1

	state.throttleOut = throttleCmd
	state.brakeOut = brakeCmd

	local inNeutral = state.gear == 0
	local clutchBlocked = inNeutral
		or (state.shifting and not isDct)
		or input.clutchHeld
		or not input.isOn
	local clutchEngage = if clutchBlocked
		then 0
		else math.clamp(
			math.abs(input.forwardSpeedMs) / math.max(tune.clutchEngageSpeedMs, 0.1),
			0.25,
			1
		)
	state.clutchEngage = clutchEngage

	local wheelRpm = (
		math.abs(input.driveWheelAvgRadSec)
		* math.abs(gearRatio)
		* tune.finalDrive
		* 60
	) / Units.TWO_PI
	local freeRpm = if input.isOn
		then tune.idleRpm + (tune.redlineRpm - tune.idleRpm) * math.max(throttleCmd, 0.05)
		else 0
	if input.launchControlActive and input.isOn and state.gear == 1 and input.launchRpm ~= nil then
		local launchCap = math.clamp(input.launchRpm, tune.idleRpm, tune.redlineRpm)
		freeRpm = math.min(freeRpm, launchCap)
		if math.abs(input.forwardSpeedMs) < 1.5 and throttleCmd > 0.5 then
			freeRpm = math.max(freeRpm, launchCap)
		end
	end
	local coupledFloor = if input.isOn then tune.idleRpm else 0
	local targetRpm = math.clamp(
		freeRpm * (1 - clutchEngage) + math.max(wheelRpm, coupledFloor) * clutchEngage,
		0,
		tune.redlineRpm
	)
	local rpmAlpha = 1
		- math.exp(-math.clamp(math.max(tune.rpmResponseRate, 0) * math.max(dt, 0), 0, MAX_EXP_ARG))
	state.rpm = state.rpm + (targetRpm - state.rpm) * rpmAlpha

	local boostMult = 1
	if tune.forcedInduction ~= nil then
		boostMult = ForcedInduction.step(
			state.forcedInduction,
			tune.forcedInduction,
			state.rpm,
			throttleCmd,
			input.isOn,
			dt,
			tune.redlineRpm
		)
	else
		ForcedInduction.resetState(state.forcedInduction)
	end

	local baseTorqueNm = if input.isOn then Powertrain.evaluateTorqueNm(tune, state.rpm) else 0
	local engineTorqueNm = baseTorqueNm * boostMult
	state.torqueNm = engineTorqueNm

	local shiftTorqueMult = if state.shifting then dctRetention else 1
	local canDrive = not inNeutral
		and not input.clutchHeld
		and input.isOn
		and (not state.shifting or isDct)
	local wheelDriveTorqueNm = if canDrive
		then engineTorqueNm
			* throttleCmd
			* extScale
			* shiftTorqueMult
			* gearRatio
			* tune.finalDrive
			* math.clamp(tune.drivetrainEfficiency, 0, 1)
		else 0

	result.wheelDriveTorqueNm = wheelDriveTorqueNm
	result.serviceBrakeTorqueNm = brakeCmd * math.max(tune.maxBrakeTorqueNm, 0)
	result.pBrakeTorqueNm = if input.pBrake then math.max(tune.maxPBrakeTorqueNm, 0) else 0
	result.engineBrakeTorqueNm = if not inNeutral
			and not state.shifting
			and not input.clutchHeld
			and input.isOn
			and throttleCmd < 0.05
		then math.max(tune.engineBrakeTorqueNm, 0) * (state.rpm / math.max(tune.redlineRpm, 1))
		else 0
	result.aeroDragN = Powertrain.computeAeroDragN(tune, input.forwardSpeedMs)
	result.engineTorqueNm = engineTorqueNm
	result.rpm = state.rpm
	result.gear = state.gear
	result.shifting = state.shifting
	result.throttleOut = throttleCmd
	result.brakeOut = brakeCmd
	result.currentRatio = gearRatio
	result.boostBar = state.forcedInduction.boostBar
	return result
end

return table.freeze(Powertrain)
