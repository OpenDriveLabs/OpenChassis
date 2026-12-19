--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Assists = Physics.Assists
local Powertrain = Physics.Powertrain
local Steering = Physics.Steering
local Units = Physics.Units

local CornerTractionStep = require("./CornerTractionStep")
local DriveTypes = require("./DriveTypes")
local NextGenCornerStep = require("./NextGenCornerStep")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")
local Types = require("../Shared/Types")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune
type SuspensionState = SuspensionRuntime.SuspensionState
type PhysicsModifiers = Types.PhysicsModifiers
type NextGenState = NextGenCornerStep.NextGenState

local VehicleDriveController = {}

local cornerGrounded = table.create(8, false)
local cornerIsFront = table.create(8, false)
local cornerIsLeft = table.create(8, false)
local cornerDriven = table.create(8, false)
local cornerSlipRatio = table.create(8, 0)

local assistsInput: Physics.AssistsInput = {
	speedMs = 0,
	forwardSpeedMs = 0,
	yawRateRadSec = 0,
	steerAngleRad = 0,
	wheelbaseMeters = 2.6,
	throttleInput = 0,
	brakeInput = 0,
	gear = 1,
	absOverrideEnabled = true,
	tcsOverrideEnabled = true,
	escOverrideEnabled = true,
	cornerCount = 0,
	cornerGrounded = cornerGrounded,
	cornerIsFront = cornerIsFront,
	cornerIsLeft = cornerIsLeft,
	cornerDriven = cornerDriven,
	cornerSlipRatio = cornerSlipRatio,
}

local ptInput: Physics.PowertrainInput = {
	rawThrottle = 0,
	rawBrake = 0,
	forwardSpeedMs = 0,
	driveWheelAvgRadSec = 0,
	autoMode = true,
	transMode = "Auto",
	torqueMultiplier = 1,
	launchControlActive = false,
	launchRpm = 4200,
	pBrake = false,
	clutchHeld = false,
	shiftUpQueued = false,
	shiftDownQueued = false,
	isOn = true,
}

local function updateMouseSteerTarget(state: DriveState, tune: VehicleTune)
	if not state.input.mouseSteerActive then
		return
	end
	local localPlayer = Players.LocalPlayer
	local mouse = if localPlayer ~= nil then localPlayer:GetMouse() else nil
	if mouse == nil then
		return
	end
	local msWidth = math.max(1, mouse.ViewSizeX * tune.Peripherals.MSteerWidth / 200)
	local mdZone = tune.Peripherals.MSteerDZone / 100
	local mST = (mouse.X - mouse.ViewSizeX / 2) / msWidth
	if math.abs(mST) <= mdZone then
		state.input.steerTarget = 0
	else
		local clamped = math.clamp(math.abs(mST) - mdZone, 0, 1 - mdZone) / (1 - mdZone)
		state.input.steerTarget = (clamped ^ tune.MSteerExp) * math.sign(mST)
	end
end

local function stepSteering(
	state: DriveState,
	tune: VehicleTune,
	susState: SuspensionState,
	speedMs: number,
	dt: number
): number
	updateMouseSteerTarget(state, tune)
	state.steerCurrent = Steering.stepSteerInput(
		state.steerCurrent,
		state.input.steerTarget,
		speedMs,
		tune.BasicSteering,
		dt
	)
	local maxSteerRad = Steering.computeMaxSteerRad(tune.BasicSteering, speedMs)
	local centerSteerRad = state.steerCurrent * maxSteerRad
	local leftRad, rightRad = Steering.computeAckermannAngles(
		centerSteerRad,
		state.wheelbaseMeters,
		state.trackWidthMeters,
		tune.BasicSteering.ackermannFactor
	)

	for _, corner in susState.corners do
		if corner.canSteer == 2 and corner.isFront then
			if corner.name == "FL" then
				corner.steerAngleRad = leftRad
			elseif corner.name == "FR" then
				corner.steerAngleRad = rightRad
			else
				corner.steerAngleRad = centerSteerRad
			end
		else
			corner.steerAngleRad = 0
		end
	end

	return centerSteerRad
end

function VehicleDriveController.step(
	state: DriveState,
	tune: VehicleTune,
	susState: SuspensionState,
	weightBrick: BasePart,
	dt: number,
	modifiers: PhysicsModifiers?,
	nextGenState: NextGenState?
): number
	if dt <= 0 then
		return 0
	end

	local chassisCf = weightBrick.CFrame
	local chassisLook = chassisCf.LookVector
	local vChassisMs = weightBrick.AssemblyLinearVelocity * Units.METERS_PER_STUD
	local forwardSpeedMs = vChassisMs:Dot(chassisLook)
	local speedMs = vChassisMs.Magnitude

	local driveSum = 0
	local driveCount = 0
	local count = #susState.corners
	for i, corner in susState.corners do
		cornerGrounded[i] = corner.output.grounded and corner.output.normalForceN > 0
		cornerIsFront[i] = corner.isFront
		cornerIsLeft[i] = corner.isLeft
		cornerDriven[i] = corner.driven
		cornerSlipRatio[i] = corner.slipRatio
		if corner.driven then
			driveSum += math.abs(corner.wheelOmegaRadSec)
			driveCount += 1
		end
	end

	local driveWheelAvgRadSec = if driveCount > 0 then driveSum / driveCount else 0
	local centerSteerRad = stepSteering(state, tune, susState, speedMs, dt)

	assistsInput.speedMs = speedMs
	assistsInput.forwardSpeedMs = forwardSpeedMs
	assistsInput.yawRateRadSec = -weightBrick.AssemblyAngularVelocity.Y
	assistsInput.steerAngleRad = centerSteerRad
	assistsInput.wheelbaseMeters = state.wheelbaseMeters
	assistsInput.throttleInput = state.input.rawThrottle
	assistsInput.brakeInput = state.input.rawBrake
	assistsInput.gear = state.powertrain.gear
	assistsInput.absOverrideEnabled = state.absEnabled
	assistsInput.tcsOverrideEnabled = state.tcsEnabled
	assistsInput.escOverrideEnabled = state.escEnabled
	assistsInput.cornerCount = count
	Assists.evaluateInto(tune.Simcade.assists, assistsInput, state.assistsOut)

	state.absActive = state.assistsOut.absActive
	state.tcsActive = state.assistsOut.tcsActive
	state.escActive = state.assistsOut.escActive

	local ptMode: Physics.TransmissionMode = if state.transMode == "Semi"
		then "DCT"
		elseif state.transMode == "Manual" then "Manual"
		else "Auto"
	ptInput.rawThrottle = state.input.rawThrottle
	ptInput.rawBrake = state.input.rawBrake
	ptInput.forwardSpeedMs = forwardSpeedMs
	ptInput.driveWheelAvgRadSec = driveWheelAvgRadSec
	ptInput.autoMode = ptMode ~= "Manual"
	ptInput.transMode = ptMode
	local torqueMult = state.assistsOut.throttleScale
		* (if modifiers ~= nil then modifiers.torqueMultiplier else 1)
	ptInput.torqueMultiplier = torqueMult
	ptInput.launchControlActive = state.assistsOut.launchActive
	ptInput.launchRpm = tune.Simcade.assists.launchRpm
	ptInput.pBrake = state.pBrake
	ptInput.clutchHeld = state.input.clutchHeld or state.clutchPressing
	ptInput.shiftUpQueued = state.input.shiftUpQueued
	ptInput.shiftDownQueued = state.input.shiftDownQueued
	ptInput.isOn = state.isOn

	state.input.shiftUpQueued = false
	state.input.shiftDownQueued = false

	local ptOut =
		Powertrain.step(state.powertrain, tune.BasicPowertrain, ptInput, dt, state.powertrainOut)
	state.rpm = ptOut.rpm
	state.gear = ptOut.gear
	state.shifting = ptOut.shifting
	state.throttleOut = ptOut.throttleOut
	state.brakeOut = ptOut.brakeOut
	state.currentRatio = ptOut.currentRatio
	state.torqueTotal = ptOut.engineTorqueNm
	state.outTorque = ptOut.wheelDriveTorqueNm
	state.boostBar = ptOut.boostBar

	local biasOffset = if modifiers ~= nil then modifiers.brakeBiasOffset else nil
	if nextGenState ~= nil then
		susState.aeroForce.Force =
			NextGenCornerStep.computeAeroForceWorld(nextGenState, susState, modifiers)
		NextGenCornerStep.stepCorners(nextGenState, state, tune, susState, ptOut, dt, biasOffset)
	else
		local totalForce = if math.abs(ptOut.aeroDragN) > 1e-4
			then chassisLook * (ptOut.aeroDragN * Units.FORCE_N_TO_ROBLOX)
			else Vector3.zero
		if modifiers ~= nil and modifiers.extraForceWorld ~= nil then
			local extra = modifiers.extraForceWorld
			totalForce += Vector3.new(extra.x, extra.y, extra.z) * Units.FORCE_N_TO_ROBLOX
		end
		susState.aeroForce.Force = totalForce
		CornerTractionStep.stepCorners(state, tune, susState, weightBrick, ptOut, dt, biasOffset)
	end

	return centerSteerRad
end

return table.freeze(VehicleDriveController)
