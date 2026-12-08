--!strict
--!native
--!optimize 2

local PowertrainTypes = require("./PowertrainTypes")
local Units = require("./Units")

export type BasicPowertrainTune = PowertrainTypes.BasicPowertrainTune
export type PowertrainState = PowertrainTypes.PowertrainState
export type PowertrainInput = PowertrainTypes.PowertrainInput
export type PowertrainOutput = PowertrainTypes.PowertrainOutput

local MAX_EXP_ARG = 50
local REST_SWITCH_SPEED_MS = 1.2

local Powertrain = {}

local function smoothAxis(
	current: number,
	target: number,
	riseRate: number,
	fallRate: number,
	dt: number
): number
	if dt <= 0 then
		return math.clamp(current, 0, 1)
	end
	if current < target then
		return math.min(target, current + math.max(riseRate, 0) * dt)
	elseif current > target then
		return math.max(target, current - math.max(fallRate, 0) * dt)
	end
	return target
end

local function startShift(state: PowertrainState, targetGear: number, durationSec: number)
	state.shifting = true
	state.shiftTargetGear = targetGear
	state.shiftTimer = math.max(durationSec, 0)
end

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

	state.throttleSmoothed =
		smoothAxis(state.throttleSmoothed, rawT, tune.throttleRiseRate, tune.throttleFallRate, dt)
	state.brakeSmoothed =
		smoothAxis(state.brakeSmoothed, rawB, tune.brakeRiseRate, tune.brakeFallRate, dt)

	if state.shifting then
		state.shiftTimer -= math.max(dt, 0)
		if state.shiftTimer <= 0 then
			state.shifting = false
			state.shiftTimer = 0
			state.gear = state.shiftTargetGear
		end
	end

	if input.autoMode and not state.shifting then
		if math.abs(input.forwardSpeedMs) < REST_SWITCH_SPEED_MS then
			if rawB > 0.1 and rawT <= 0.05 and state.gear >= 0 then
				state.gear = -1
			elseif rawT > 0.1 and rawB <= 0.05 and state.gear <= 0 then
				state.gear = 1
			end
		elseif state.gear == 0 then
			state.gear = 1
		end
	end

	local swapPedals = input.autoMode and state.gear == -1
	local throttleCmd = if swapPedals then state.brakeSmoothed else state.throttleSmoothed
	local brakeCmd = if swapPedals then state.throttleSmoothed else state.brakeSmoothed

	local maxGear = math.max(#tune.gearRatios, 1)
	if not state.shifting then
		if input.shiftUpQueued and state.gear < maxGear then
			if input.autoMode or state.gear >= 1 then
				startShift(state, state.gear + 1, tune.shiftDurationSec)
			else
				state.gear += 1
			end
		elseif input.shiftDownQueued and state.gear > -1 then
			if state.gear > 1 then
				startShift(state, state.gear - 1, tune.shiftDurationSec)
			else
				state.gear -= 1
			end
		elseif input.autoMode and state.gear >= 1 and input.isOn then
			if state.rpm >= tune.shiftUpRpm and throttleCmd > 0.15 and state.gear < maxGear then
				startShift(state, state.gear + 1, tune.shiftDurationSec)
			elseif state.gear > 1 then
				local prevRatio = tune.gearRatios[state.gear - 1] or 0
				local predRpm = (
					math.abs(input.driveWheelAvgRadSec)
					* prevRatio
					* tune.finalDrive
					* 60
				) / Units.TWO_PI
				if predRpm < tune.shiftDownRpm then
					startShift(state, state.gear - 1, tune.shiftDurationSec)
				end
			end
		end
	end

	local gearRatio = if state.gear == -1
		then -math.max(tune.reverseRatio, 0)
		elseif state.gear >= 1 then (tune.gearRatios[state.gear] or 0)
		else 0
	state.currentRatio = gearRatio

	if not input.isOn then
		state.revLimiting = false
		throttleCmd = 0
	else
		if state.rpm >= tune.redlineRpm then
			state.revLimiting = true
		elseif state.rpm < tune.redlineRpm - math.max(tune.revBounceRpm, 1) then
			state.revLimiting = false
		end
		if state.shifting or state.revLimiting then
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

	state.throttleOut = throttleCmd
	state.brakeOut = brakeCmd

	local inNeutral = state.gear == 0
	local clutchEngage = if inNeutral
			or state.shifting
			or input.clutchHeld
			or not input.isOn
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
	local coupledFloor = if input.isOn then tune.idleRpm else 0
	local targetRpm = math.clamp(
		freeRpm * (1 - clutchEngage) + math.max(wheelRpm, coupledFloor) * clutchEngage,
		0,
		tune.redlineRpm
	)
	local rpmAlpha = 1
		- math.exp(-math.clamp(math.max(tune.rpmResponseRate, 0) * math.max(dt, 0), 0, MAX_EXP_ARG))
	state.rpm = state.rpm + (targetRpm - state.rpm) * rpmAlpha

	local engineTorqueNm = if input.isOn then Powertrain.evaluateTorqueNm(tune, state.rpm) else 0
	state.torqueNm = engineTorqueNm

	local wheelDriveTorqueNm = if not inNeutral
			and not state.shifting
			and not input.clutchHeld
			and input.isOn
		then engineTorqueNm * throttleCmd * gearRatio * tune.finalDrive * math.clamp(
			tune.drivetrainEfficiency,
			0,
			1
		)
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
	return result
end

return table.freeze(Powertrain)
