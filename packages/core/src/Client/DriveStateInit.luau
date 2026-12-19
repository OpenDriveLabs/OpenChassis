--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Assists = Physics.Assists
local Powertrain = Physics.Powertrain
local Units = Physics.Units

local DriveTypes = require("./DriveTypes")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig
type DriveState = DriveTypes.DriveState
type WheelCornerState = SuspensionRuntime.WheelCornerState

local DriveStateInit = {}

local function computeGeometryMeters(corners: { WheelCornerState }): (number, number)
	local frontZSum = 0
	local frontCount = 0
	local rearZSum = 0
	local rearCount = 0
	local minFrontX = math.huge
	local maxFrontX = -math.huge

	for _, corner in corners do
		local pos = corner.mountLocalPos
		if corner.isFront then
			frontZSum += pos.Z
			frontCount += 1
			if pos.X < minFrontX then
				minFrontX = pos.X
			end
			if pos.X > maxFrontX then
				maxFrontX = pos.X
			end
		else
			rearZSum += pos.Z
			rearCount += 1
		end
	end

	local wheelbaseM = 2.6
	if frontCount > 0 and rearCount > 0 then
		local avgFrontZ = frontZSum / frontCount
		local avgRearZ = rearZSum / rearCount
		wheelbaseM = math.max(Units.studsToMeters(math.abs(avgRearZ - avgFrontZ)), 1.2)
	end

	local trackM = 1.6
	if frontCount >= 2 and maxFrontX > minFrontX then
		trackM = math.max(Units.studsToMeters(maxFrontX - minFrontX), 0.8)
	end

	return wheelbaseM, trackM
end

function DriveStateInit.createState(
	rig: ResolvedRig,
	tune: VehicleTune,
	corners: { WheelCornerState }
): (DriveState, VehicleTune)
	local ptState = Powertrain.createState(tune.BasicPowertrain)
	local ptOut = Powertrain.step(ptState, tune.BasicPowertrain, {
		rawThrottle = 0,
		rawBrake = 0,
		forwardSpeedMs = 0,
		driveWheelAvgRadSec = 0,
		autoMode = tune.TransModes[1] == "Auto",
		pBrake = false,
		clutchHeld = false,
		shiftUpQueued = false,
		shiftDownQueued = false,
		isOn = tune.AutoStart and (tune.Engine or tune.Electric),
	}, 0)

	local wheelbaseM, trackWidthM = computeGeometryMeters(corners)

	local state: DriveState = {
		isOn = tune.AutoStart and (tune.Engine or tune.Electric),
		transMode = tune.TransModes[1],
		throttleOut = 0,
		brakeOut = 0,
		steerCurrent = 0,
		clutchPressing = false,
		playerClutch = false,
		gear = ptState.gear,
		currentRatio = ptState.currentRatio,
		shifting = false,
		rpm = ptState.rpm,
		torqueTotal = ptState.torqueNm,
		outTorque = 0,
		pBrake = false,
		tcsEnabled = tune.TCSEnabled,
		tcsActive = false,
		absEnabled = tune.ABSEnabled,
		absActive = false,
		escEnabled = tune.ESCEnabled and tune.TCSEnabled,
		escActive = false,
		csEnabled = tune.CSEnabled,
		velocity = Vector3.zero,
		oldVelocity = Vector3.zero,
		acceleration = Vector3.zero,
		centerCFrame = VehicleRig.computeCenter(rig.wheels),
		stepCount = 0,
		stepDtSim = 0,
		avgWheelSpeed = 0,
		driveWheelSpeed = 0,
		maxWheelSpin = 0,
		wheelbaseMeters = wheelbaseM,
		trackWidthMeters = trackWidthM,
		flipWaitClock = os.clock(),
		flipDebouncing = false,
		flipResetClock = os.clock(),
		powertrain = ptState,
		powertrainOut = ptOut,
		assistsOut = Assists.createOutput(#corners),
		boostBar = 0,
		input = {
			rawThrottle = 0,
			rawBrake = 0,
			steerTarget = 0,
			steerLeftHeld = false,
			steerRightHeld = false,
			mouseSteerActive = false,
			lastInputGamepad = false,
			lastInputMobile = false,
			clutchHeld = false,
			shiftUpQueued = false,
			shiftDownQueued = false,
		},
	}

	return state, tune
end

function DriveStateInit.resetState(state: DriveState, tune: VehicleTune)
	Powertrain.resetState(state.powertrain, tune.BasicPowertrain)
	state.throttleOut = 0
	state.brakeOut = 0
	state.steerCurrent = 0
	state.clutchPressing = false
	state.playerClutch = false
	state.pBrake = false
	state.input.rawThrottle = 0
	state.input.rawBrake = 0
	state.input.steerTarget = 0
	state.input.shiftUpQueued = false
	state.input.shiftDownQueued = false
	state.shifting = false
	state.gear = state.powertrain.gear
	state.rpm = state.powertrain.rpm
	state.currentRatio = state.powertrain.currentRatio
	state.torqueTotal = state.powertrain.torqueNm
	state.outTorque = 0
	state.boostBar = 0
	state.absActive = false
	state.tcsActive = false
	state.escActive = false
	state.velocity = Vector3.zero
	state.oldVelocity = Vector3.zero
	state.acceleration = Vector3.zero
end

return table.freeze(DriveStateInit)
