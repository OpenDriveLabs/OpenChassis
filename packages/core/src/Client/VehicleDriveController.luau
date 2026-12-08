--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Powertrain = Physics.Powertrain
local Steering = Physics.Steering
local Tire = Physics.Tire
local Units = Physics.Units

local DriveTypes = require("./DriveTypes")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune
type SuspensionState = SuspensionRuntime.SuspensionState

local VehicleDriveController = {}

local tireInput: Physics.TireCornerInput = {
	grounded = false,
	normalForceN = 0,
	cornerMassKg = 0,
	wheelRadiusMeters = 0,
	vLongMs = 0,
	vLatMs = 0,
	driveTorqueNm = 0,
	brakeTorqueNm = 0,
}

local tireOut: Physics.TireCornerOutput = {
	fxN = 0,
	fyN = 0,
	impulseLongNs = 0,
	impulseLatNs = 0,
	slipAngleRad = 0,
	gripUtilization = 0,
}

local ptInput: Physics.PowertrainInput = {
	rawThrottle = 0,
	rawBrake = 0,
	forwardSpeedMs = 0,
	driveWheelAvgRadSec = 0,
	autoMode = true,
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
	dt: number
): number
	if dt <= 0 then
		return 0
	end

	local chassisCf = weightBrick.CFrame
	local chassisUp = chassisCf.UpVector
	local chassisLook = chassisCf.LookVector
	local vChassisMs = weightBrick.AssemblyLinearVelocity * Units.METERS_PER_STUD
	local forwardSpeedMs = vChassisMs:Dot(chassisLook)
	local speedMs = vChassisMs.Magnitude

	local speedSum = 0
	local wheelCount = 0
	local driveSum = 0
	local driveCount = 0
	local maxSpin = 0

	for _, corner in susState.corners do
		wheelCount += 1
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local wheelWorld = mountWorld - chassisUp * Units.metersToStuds(corner.currTravelMeters)
		local vWheelMs = weightBrick:GetVelocityAtPosition(wheelWorld) * Units.METERS_PER_STUD
		local vWheelLong = vWheelMs:Dot(chassisLook)
		local radiusM = math.max(corner.wheelRadiusMeters, 0.05)
		local signedAngSpeed = vWheelLong / radiusM
		local absAngSpeed = math.abs(signedAngSpeed)

		corner.spinAngleRad = (corner.spinAngleRad + signedAngSpeed * dt) % Units.TWO_PI
		speedSum += math.abs(vWheelLong)
		if corner.driven then
			driveSum += absAngSpeed
			driveCount += 1
			if absAngSpeed > maxSpin then
				maxSpin = absAngSpeed
			end
		end
	end

	local driveWheelAvgRadSec = if driveCount > 0 then driveSum / driveCount else 0
	state.driveWheelSpeed = driveWheelAvgRadSec
	state.avgWheelSpeed = if wheelCount > 0 then speedSum / wheelCount else 0
	state.maxWheelSpin = maxSpin

	local centerSteerRad = stepSteering(state, tune, susState, speedMs, dt)

	ptInput.rawThrottle = state.input.rawThrottle
	ptInput.rawBrake = state.input.rawBrake
	ptInput.forwardSpeedMs = forwardSpeedMs
	ptInput.driveWheelAvgRadSec = driveWheelAvgRadSec
	ptInput.autoMode = state.transMode == "Auto"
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
	state.tcsActive = false
	state.absActive = false
	state.escActive = false

	if math.abs(ptOut.aeroDragN) > 1e-4 then
		local aeroImpulse = chassisLook * (ptOut.aeroDragN * dt * Units.FORCE_N_TO_ROBLOX)
		weightBrick:ApplyImpulseAtPosition(aeroImpulse, chassisCf.Position)
	end

	local effectiveDriveBias = if tune.Config == "FWD"
		then 0
		elseif tune.Config == "RWD" then 1
		else math.clamp(tune.BasicPowertrain.driveBias, 0, 1)
	local brakeBias = math.clamp(tune.BasicPowertrain.brakeBias, 0, 1)
	local pBrakeBias = math.clamp(tune.BasicPowertrain.pBrakeBias, 0, 1)
	local frontCount = math.max(susState.frontCount, 1)
	local rearCount = math.max(susState.rearCount, 1)

	for _, corner in susState.corners do
		if not corner.output.grounded or corner.output.normalForceN <= 0 then
			continue
		end

		local normal = corner.contactNormal
		local baseForward = (chassisCf * CFrame.Angles(0, -corner.steerAngleRad, 0)).LookVector
		local wForward = baseForward - normal * baseForward:Dot(normal)
		if wForward.Magnitude < 1e-4 then
			continue
		end
		wForward = wForward.Unit
		local wRight = wForward:Cross(normal)
		if wRight.Magnitude < 1e-4 then
			continue
		end
		wRight = wRight.Unit

		local vContactMs = weightBrick:GetVelocityAtPosition(corner.contactPos)
			* Units.METERS_PER_STUD
		local axleCount = if corner.isFront then frontCount else rearCount
		local axleShare = if corner.isFront then (1 - effectiveDriveBias) else effectiveDriveBias

		local cornerDriveNm = if corner.driven
			then (ptOut.wheelDriveTorqueNm * axleShare) / axleCount
			else 0
		local serviceBrakeShare = if corner.isFront then brakeBias else (1 - brakeBias)
		local pBrakeShare = if corner.isFront then pBrakeBias else (1 - pBrakeBias)
		local engineBrakeShare = if corner.driven then axleShare / axleCount else 0
		local cornerBrakeNm = (ptOut.serviceBrakeTorqueNm * serviceBrakeShare) / axleCount
			+ (ptOut.pBrakeTorqueNm * pBrakeShare) / axleCount
			+ ptOut.engineBrakeTorqueNm * engineBrakeShare

		tireInput.grounded = true
		tireInput.normalForceN = corner.output.normalForceN
		tireInput.cornerMassKg = corner.calibration.cornerMassKg
		tireInput.wheelRadiusMeters = corner.wheelRadiusMeters
		tireInput.vLongMs = vContactMs:Dot(wForward)
		tireInput.vLatMs = vContactMs:Dot(wRight)
		tireInput.driveTorqueNm = cornerDriveNm
		tireInput.brakeTorqueNm = cornerBrakeNm

		Tire.solveCornerInto(tune.BasicTire, tireInput, dt, tireOut)

		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local wheelWorld = mountWorld - chassisUp * Units.metersToStuds(corner.currTravelMeters)
		local horizImpulse = (wForward * tireOut.impulseLongNs + wRight * tireOut.impulseLatNs)
			* Units.FORCE_N_TO_ROBLOX
		weightBrick:ApplyImpulseAtPosition(horizImpulse, wheelWorld)
	end

	return centerSteerRad
end

return table.freeze(VehicleDriveController)
