--!strict

local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune

local TransmissionController = {}

local function getGearRatio(tune: VehicleTune, state: DriveState, gear: number): number
	local idx = gear + 2 + state.parkingGearOffset
	return tune.Ratios[math.clamp(idx, 1, #tune.Ratios)] or 0
end

function TransmissionController.stepAuto(state: DriveState, tune: VehicleTune)
	if not state.isOn or state.transMode ~= "Auto" then
		return
	end

	local fFD = tune.FinalDrive * tune.FDMult
	local fFDr = fFD * 30 / math.pi

	if
		tune.AutoShiftVers == "Old"
		and (state.gear == 0 or (state.parkingGearEnabled and state.gear == -2))
	then
		state.gear = 1
		state.clutchPressing = false
	end

	if state.gear >= 1 then
		if
			state.gear == 1
			and state.brakeSmoothed > 0
			and state.velocity.Magnitude < 5
			and tune.AutoShiftVers == "Old"
		then
			state.gear = -1
			state.clutchPressing = false
		elseif state.velocity.Magnitude > 5 and tune.ClutchType ~= "CVT" then
			if tune.AutoShiftMode == "RPM" then
				if state.rpm > tune.ShiftRPM + tune.AutoUpThresh then
					if not state.input.shiftUpQueued and not state.shifting then
						state.input.shiftUpQueued = true
					end
				elseif state.gear > 1 then
					local prevRatio = getGearRatio(tune, state, state.gear - 1)
					local downshiftRpm = math.max(
						math.min(state.maxWheelSpin * prevRatio * fFDr, tune.Redline + 100),
						0
					)
					if
						downshiftRpm < tune.ShiftRPM - tune.AutoDownThresh
						and not state.input.shiftDownQueued
						and not state.shifting
					then
						state.input.shiftDownQueued = true
					end
				end
			else
				local upshiftSpeed = if state.currentRatio * fFD ~= 0
					then math.ceil(
						state.wheelDiameterRatio
							* (tune.ShiftRPM + tune.AutoUpThresh)
							/ state.currentRatio
							/ fFD
					)
					else math.huge
				if state.velocity.Magnitude > upshiftSpeed then
					if not state.input.shiftUpQueued and not state.shifting then
						state.input.shiftUpQueued = true
					end
				elseif state.gear > 1 then
					local prevRatio = getGearRatio(tune, state, state.gear - 1)
					local downshiftSpeed = if prevRatio * fFD ~= 0
						then math.ceil(
							state.wheelDiameterRatio
								* (tune.ShiftRPM - tune.AutoDownThresh)
								/ prevRatio
								/ fFD
						)
						else 0
					if
						state.velocity.Magnitude < downshiftSpeed
						and not state.input.shiftDownQueued
						and not state.shifting
					then
						state.input.shiftDownQueued = true
					end
				end
			end
		end
	elseif
		state.throttleSmoothed > 0
		and state.velocity.Magnitude < 5
		and tune.AutoShiftVers == "Old"
	then
		state.gear = 1
		state.clutchPressing = false
	end
end

local function finishShiftUp(state: DriveState, tune: VehicleTune)
	state.input.shiftUpQueued = false
	state.shifting = false
	state.shiftDirection = 0
	state.shiftTimer = 0
	if state.transMode ~= "Manual" and not state.isOn then
		return
	end
	local nextGearIdx = math.min(state.gear + 3 + state.parkingGearOffset, #tune.Ratios)
	if nextGearIdx > 3 + state.parkingGearOffset and tune.ClutchType == "CVT" then
		return
	end
	state.gear = math.min(state.gear + 1, #tune.Ratios - 2 - state.parkingGearOffset)
	if
		state.transMode ~= "Manual"
		or (state.transMode == "Manual" and state.gear == 1 and state.isOn)
	then
		state.clutchPressing = false
	end
end

local function finishShiftDown(state: DriveState, _tune: VehicleTune)
	state.input.shiftDownQueued = false
	state.shifting = false
	state.shiftDirection = 0
	state.shiftTimer = 0
	if state.transMode ~= "Manual" and not state.isOn then
		return
	end
	state.gear = math.max(state.gear - 1, if state.velocity.Magnitude > 5 then -1 else -2)
	if
		state.transMode ~= "Manual"
		or (state.transMode == "Manual" and state.gear == -1 and state.isOn)
	then
		state.clutchPressing = false
	end
end

function TransmissionController.stepGear(state: DriveState, tune: VehicleTune, dt: number)
	local fFD = tune.FinalDrive * tune.FDMult
	local fFDr = fFD * 30 / math.pi

	if state.shifting then
		if state.shiftDirection == 1 then
			if tune.AutoShiftType == "DCT" then
				state.shiftTimer -= dt
				if state.shiftTimer <= 0 or not state.isOn then
					finishShiftUp(state, tune)
				end
			else
				local nextRatio = getGearRatio(tune, state, state.gear + 1)
				local targetRpm = math.max(
					math.min(state.maxWheelSpin * nextRatio * fFDr, tune.Redline - tune.RevBounce),
					tune.IdleRPM
				)
				state.shiftTimer -= dt
				if
					state.rpm <= targetRpm
					or not state.isOn
					or state.input.shiftDownQueued
					or state.shiftTimer <= 0
				then
					finishShiftUp(state, tune)
				end
			end
		elseif state.shiftDirection == -1 then
			if tune.AutoShiftType == "DCT" then
				state.shiftTimer -= dt
				if state.shiftTimer <= 0 or not state.isOn then
					finishShiftDown(state, tune)
				end
			else
				local prevRatio = getGearRatio(tune, state, state.gear - 1)
				local targetRpm = math.max(
					math.min(state.maxWheelSpin * prevRatio * fFDr, tune.Redline - tune.RevBounce),
					tune.IdleRPM
				)
				state.shiftTimer -= dt
				if
					state.rpm >= targetRpm
					or not state.isOn
					or state.input.shiftUpQueued
					or state.shiftTimer <= 0
				then
					finishShiftDown(state, tune)
				end
			end
		end
		return
	end

	local maxGear = #tune.Ratios - 2 - state.parkingGearOffset
	local minGear = -1 - state.parkingGearOffset

	if state.input.shiftUpQueued then
		if
			(state.transMode == "Manual" and not state.clutchPressing)
			or (state.transMode == "Manual" and tune.ClutchRel and state.throttleSmoothed > 0)
			or state.gear == maxGear
			or (state.transMode ~= "Manual" and not state.isOn)
		then
			state.input.shiftUpQueued = false
			return
		end

		if state.transMode ~= "Manual" and tune.ClutchType ~= "CVT" and state.gear > 0 then
			state.shifting = true
			state.shiftDirection = 1
			state.shiftTimer = if tune.AutoShiftType == "DCT" then tune.ShiftUpTime else 0.75
			return
		end

		finishShiftUp(state, tune)
	elseif state.input.shiftDownQueued then
		if
			(state.transMode == "Manual" and not state.clutchPressing)
			or state.gear == minGear
			or (state.transMode ~= "Manual" and not state.isOn)
		then
			state.input.shiftDownQueued = false
			return
		end

		if state.transMode ~= "Manual" and state.gear > 1 then
			state.shifting = true
			state.shiftDirection = -1
			state.shiftTimer = if tune.AutoShiftType == "DCT" then tune.ShiftDnTime else 0.75
			return
		end

		finishShiftDown(state, tune)
	end
end

return table.freeze(TransmissionController)
