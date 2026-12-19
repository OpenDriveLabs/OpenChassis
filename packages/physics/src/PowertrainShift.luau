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
	dt: number,
	allowQueuedShift: boolean?
): (number, number)
	local justCompleted = false
	if state.shifting then
		state.shiftTimer -= math.max(dt, 0)
		if state.shiftTimer <= 0 then
			local prevGear = state.gear
			state.shifting = false
			state.shiftTimer = 0
			state.gear = state.shiftTargetGear
			justCompleted = true
			if state.gear > prevGear and state.gear >= 1 then
				local newRatio = tune.gearRatios[state.gear] or 0
				local newWheelRpm = (
					math.abs(input.driveWheelAvgRadSec)
					* math.abs(newRatio)
					* tune.finalDrive
					* 60
				) / Units.TWO_PI
				local syncCap = math.clamp(math.max(newWheelRpm, tune.idleRpm), 0, tune.redlineRpm)
				if state.rpm > syncCap then
					state.rpm = syncCap
				end
			end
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
	local rawThrottleCmd = if swapPedals then rawB else rawT
	local rawBrakeCmd = if swapPedals then rawT else rawB
	-- Close residual throttle immediately when braking with the gas pedal released.
	if rawBrakeCmd > 0.1 and rawThrottleCmd <= 0.05 then
		if swapPedals then
			state.brakeSmoothed = 0
		else
			state.throttleSmoothed = 0
		end
	end
	local throttleCmd = if swapPedals then state.brakeSmoothed else state.throttleSmoothed
	local brakeCmd = if swapPedals then state.throttleSmoothed else state.brakeSmoothed

	local shiftDuration = if isDct
		then math.max(tune.dctShiftDurationSec or math.min(tune.shiftDurationSec, 0.06), 0.01)
		else tune.shiftDurationSec

	local allowQueued = allowQueuedShift ~= false
	local maxGear = math.max(#tune.gearRatios, 1)
	if not state.shifting then
		if allowQueued and input.shiftUpQueued and state.gear < maxGear then
			if isAutoLike or state.gear >= 1 then
				startShift(state, state.gear + 1, shiftDuration)
			else
				state.gear += 1
			end
		elseif allowQueued and input.shiftDownQueued and state.gear > -1 then
			if state.gear > 1 then
				startShift(state, state.gear - 1, shiftDuration)
			else
				state.gear -= 1
			end
		elseif not justCompleted and isAutoLike and state.gear >= 1 and input.isOn then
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

function PowertrainShift.resolveLimits(
	state: PowertrainState,
	tune: BasicPowertrainTune,
	input: PowertrainInput,
	throttleCmd: number,
	dctRetention: number,
	revBounce: number
): (number, number, boolean)
	local gearRatio = if state.gear == -1
		then -math.max(tune.reverseRatio, 0)
		elseif state.gear >= 1 then (tune.gearRatios[state.gear] or 0)
		else 0
	state.currentRatio = gearRatio

	if not input.isOn then
		state.revLimiting = false
		return 0, gearRatio, false
	end
	if state.rpm >= tune.redlineRpm then
		state.revLimiting = true
	elseif state.rpm < tune.redlineRpm - revBounce then
		state.revLimiting = false
	end
	if state.shifting then
		throttleCmd *= dctRetention
	end
	if state.revLimiting then
		throttleCmd = 0
	end
	local revLimited = false
	if
		state.gear == -1
		and tune.reverseSpeedLimitMs > 0
		and -input.forwardSpeedMs >= tune.reverseSpeedLimitMs
	then
		throttleCmd = 0
		revLimited = true
	end
	return throttleCmd, gearRatio, revLimited
end

function PowertrainShift.computeTargetRpm(
	state: PowertrainState,
	tune: BasicPowertrainTune,
	input: PowertrainInput,
	throttleCmd: number,
	gearRatio: number,
	clutchEngage: number,
	absFwd: number,
	absWheel: number,
	launchCap: number
): number
	local wheelRpm = (absWheel * math.abs(gearRatio) * tune.finalDrive * 60) / Units.TWO_PI
	local freeRpm = if input.isOn
		then tune.idleRpm + (tune.redlineRpm - tune.idleRpm) * math.max(throttleCmd, 0.05)
		else 0
	if input.launchControlActive and input.isOn and state.gear == 1 and input.launchRpm ~= nil then
		freeRpm = math.min(freeRpm, launchCap)
		if absFwd < 1.5 and throttleCmd > 0.5 then
			freeRpm = math.max(freeRpm, launchCap)
		end
	end
	local coupledFloor = if input.isOn then tune.idleRpm else 0
	return math.clamp(
		freeRpm * (1 - clutchEngage) + math.max(wheelRpm, coupledFloor) * clutchEngage,
		0,
		tune.redlineRpm
	)
end

return table.freeze(PowertrainShift)
