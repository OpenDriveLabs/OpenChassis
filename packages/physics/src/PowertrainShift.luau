--!strict
--!native
--!optimize 2

local PowertrainTypes = require("./PowertrainTypes")
local Units = require("./Units")

type BasicPowertrainTune = PowertrainTypes.BasicPowertrainTune
type PowertrainState = PowertrainTypes.PowertrainState
type PowertrainInput = PowertrainTypes.PowertrainInput

local REST_SWITCH_SPEED_MS = 1.2

local PowertrainShift = {}

function PowertrainShift.smoothAxis(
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

function PowertrainShift.stepGearbox(
	state: PowertrainState,
	tune: BasicPowertrainTune,
	input: PowertrainInput,
	isAutoLike: boolean,
	isDct: boolean,
	rawT: number,
	rawB: number,
	dt: number
): (number, number)
	if state.shifting then
		state.shiftTimer -= math.max(dt, 0)
		if state.shiftTimer <= 0 then
			state.shifting = false
			state.shiftTimer = 0
			state.gear = state.shiftTargetGear
		end
	end

	if isAutoLike and not state.shifting then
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

	local swapPedals = isAutoLike and state.gear == -1
	local throttleCmd = if swapPedals then state.brakeSmoothed else state.throttleSmoothed
	local brakeCmd = if swapPedals then state.throttleSmoothed else state.brakeSmoothed

	local shiftDuration = if isDct
		then math.max(tune.dctShiftDurationSec or math.min(tune.shiftDurationSec, 0.06), 0.01)
		else tune.shiftDurationSec

	local maxGear = math.max(#tune.gearRatios, 1)
	if not state.shifting then
		if input.shiftUpQueued and state.gear < maxGear then
			if isAutoLike or state.gear >= 1 then
				startShift(state, state.gear + 1, shiftDuration)
			else
				state.gear += 1
			end
		elseif input.shiftDownQueued and state.gear > -1 then
			if state.gear > 1 then
				startShift(state, state.gear - 1, shiftDuration)
			else
				state.gear -= 1
			end
		elseif isAutoLike and state.gear >= 1 and input.isOn then
			if state.rpm >= tune.shiftUpRpm and throttleCmd > 0.15 and state.gear < maxGear then
				startShift(state, state.gear + 1, shiftDuration)
			elseif state.gear > 1 then
				local prevRatio = tune.gearRatios[state.gear - 1] or 0
				local predRpm = (
					math.abs(input.driveWheelAvgRadSec)
					* prevRatio
					* tune.finalDrive
					* 60
				) / Units.TWO_PI
				if predRpm < tune.shiftDownRpm then
					startShift(state, state.gear - 1, shiftDuration)
				end
			end
		end
	end

	return throttleCmd, brakeCmd
end

return table.freeze(PowertrainShift)
