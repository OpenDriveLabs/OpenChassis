--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local PacejkaTire = Physics.PacejkaTire
local SurfaceMap = Physics.SurfaceMap
local Units = Physics.Units
local WheelContact = Physics.WheelContact

local DriveTypes = require("./DriveTypes")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune
type SuspensionState = SuspensionRuntime.SuspensionState

local CornerTractionStep = {}

local tireInput: Physics.PacejkaCornerInput = {
	grounded = false,
	normalForceN = 0,
	cornerMassKg = 0,
	wheelRadiusMeters = 0,
	vLongMs = 0,
	vLatMs = 0,
	wheelOmegaRadSec = 0,
	camberRad = 0,
	surfaceGripScale = 1,
	surfaceStiffnessScale = 1,
	surfaceRollingScale = 1,
	driveTorqueNm = 0,
	brakeTorqueNm = 0,
	externalAccelLongMs2 = 0,
	externalAccelLatMs2 = 0,
}

local tireOut: Physics.PacejkaCornerOutput = {
	fxN = 0,
	fyN = 0,
	impulseLongNs = 0,
	impulseLatNs = 0,
	wheelOmegaNextRadSec = 0,
	slipRatio = 0,
	slipAngleRad = 0,
	effectiveMu = 0,
	gripUtilization = 0,
}

local surfOut: Physics.ResolvedSurfaceGrip = {
	gripScale = 1,
	stiffnessScale = 1,
	rollingScale = 1,
}

function CornerTractionStep.stepCorners(
	state: DriveState,
	tune: VehicleTune,
	susState: SuspensionState,
	weightBrick: BasePart,
	ptOut: Physics.PowertrainOutput,
	dt: number,
	brakeBiasOffset: number?
)
	local chassisCf = weightBrick.CFrame
	local chassisUp = chassisCf.UpVector
	local chassisLook = chassisCf.LookVector
	local chassisRight = chassisCf.RightVector
	local absReleaseAlpha = 1 - math.exp(-10 * dt)
	local effectiveDriveBias = if tune.Config == "FWD"
		then 0
		elseif tune.Config == "RWD" then 1
		else math.clamp(tune.BasicPowertrain.driveBias, 0, 1)
	local brakeBias = math.clamp(tune.BasicPowertrain.brakeBias + (brakeBiasOffset or 0), 0.1, 0.9)
	local pBrakeBias = math.clamp(tune.BasicPowertrain.pBrakeBias, 0, 1)
	local frontCount = math.max(susState.frontCount, 1)
	local rearCount = math.max(susState.rearCount, 1)

	local speedSum = 0
	local wheelCount = 0
	local driveSum = 0
	local driveCount = 0
	local maxSpin = 0

	for i, corner in susState.corners do
		wheelCount += 1
		local axleCount = if corner.isFront then frontCount else rearCount
		local axleShare = if corner.isFront then (1 - effectiveDriveBias) else effectiveDriveBias

		local cornerDriveNm = if corner.driven
			then (ptOut.wheelDriveTorqueNm * axleShare) / axleCount
			else 0
		local serviceBrakeShare = if corner.isFront then brakeBias else (1 - brakeBias)
		local pBrakeShare = if corner.isFront then pBrakeBias else (1 - pBrakeBias)
		local engineBrakeShare = if corner.driven then axleShare / axleCount else 0
		local targetBrakeScale = state.assistsOut.cornerBrakeScale[i] or 1
		if targetBrakeScale < corner.absBrakeScale then
			corner.absBrakeScale = targetBrakeScale
		else
			corner.absBrakeScale += (targetBrakeScale - corner.absBrakeScale) * absReleaseAlpha
		end
		local brakeScale = corner.absBrakeScale
		local escBrakeNm = state.assistsOut.cornerEscBrakeNm[i] or 0
		local cornerBrakeNm = (
			((ptOut.serviceBrakeTorqueNm * serviceBrakeShare) / axleCount) + escBrakeNm
		)
				* brakeScale
			+ (ptOut.pBrakeTorqueNm * pBrakeShare) / axleCount
			+ ptOut.engineBrakeTorqueNm * engineBrakeShare

		-- The rebound floor fades with the support weight, so an edge or wall gives no grip.
		local tireLoadN = if corner.output.grounded
			then WheelContact.tireLoadN(
				corner.output.normalForceN,
				corner.output.supportWeight,
				corner.output.springForceN
			)
			else 0
		local grounded = tireLoadN > 0
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local travelStuds = Units.metersToStuds(corner.currTravelMeters)
		local wheelWorld = mountWorld - chassisUp * travelStuds
		local wForward = Vector3.zAxis
		local wRight = Vector3.xAxis
		local vLongMs = 0
		local vLatMs = 0

		if grounded then
			local normal = if corner.contactNormal:Dot(chassisUp) >= 0.80
				then corner.contactNormal
				else chassisUp
			local steer = corner.steerAngleRad
			local baseForward = if steer ~= 0
				then chassisLook * math.cos(steer) + chassisRight * math.sin(steer)
				else chassisLook
			local projForward = baseForward - normal * baseForward:Dot(normal)
			if projForward.Magnitude >= 1e-4 then
				wForward = projForward.Unit
				local projRight = wForward:Cross(normal)
				if projRight.Magnitude >= 1e-4 then
					wRight = projRight.Unit
					local vContactMs = weightBrick:GetVelocityAtPosition(wheelWorld)
						* Units.METERS_PER_STUD
					vLongMs = vContactMs:Dot(wForward)
					vLatMs = vContactMs:Dot(wRight)
				else
					grounded = false
				end
			else
				grounded = false
			end
		end

		if grounded then
			SurfaceMap.resolveInto(
				corner.hitMaterial.Name,
				corner.hitWetness,
				tune.Simcade.tireCompound,
				surfOut
			)
		else
			surfOut.gripScale = 1
			surfOut.stiffnessScale = 1
			surfOut.rollingScale = 1
		end

		tireInput.grounded = grounded
		tireInput.normalForceN = tireLoadN
		tireInput.cornerMassKg = corner.calibration.cornerMassKg
		tireInput.wheelRadiusMeters = corner.wheelRadiusMeters
		tireInput.vLongMs = vLongMs
		tireInput.vLatMs = vLatMs
		tireInput.wheelOmegaRadSec = corner.wheelOmegaRadSec
		tireInput.camberRad = corner.camberRad
		tireInput.surfaceGripScale = surfOut.gripScale
		tireInput.surfaceStiffnessScale = surfOut.stiffnessScale
		tireInput.surfaceRollingScale = surfOut.rollingScale
		tireInput.driveTorqueNm = cornerDriveNm
		tireInput.brakeTorqueNm = cornerBrakeNm
		-- Gravity along the contact plane, so a slow frame does not lose a slope between substeps.
		tireInput.externalAccelLongMs2 = if grounded then -susState.gravityMs2 * wForward.Y else 0
		tireInput.externalAccelLatMs2 = if grounded then -susState.gravityMs2 * wRight.Y else 0

		PacejkaTire.solveCornerInto(tune.Simcade.pacejkaTire, tireInput, dt, tireOut)

		corner.wheelOmegaRadSec = tireOut.wheelOmegaNextRadSec
		corner.slipRatio = tireOut.slipRatio
		corner.slipAngleRad = tireOut.slipAngleRad

		local absOmega = math.abs(corner.wheelOmegaRadSec)
		speedSum += absOmega * corner.wheelRadiusMeters
		if corner.driven then
			driveSum += absOmega
			driveCount += 1
			if absOmega > maxSpin then
				maxSpin = absOmega
			end
		end

		if grounded then
			corner.tireAttachment.Position = corner.mountLocalPos - Vector3.new(0, travelStuds, 0)
			corner.tireForce.Force = (wForward * tireOut.fxN + wRight * tireOut.fyN)
				* Units.FORCE_N_TO_ROBLOX
		else
			corner.tireForce.Force = Vector3.zero
		end
	end

	state.driveWheelSpeed = if driveCount > 0 then driveSum / driveCount else 0
	state.avgWheelSpeed = if wheelCount > 0 then speedSum / wheelCount else 0
	state.maxWheelSpin = maxSpin
end

return table.freeze(CornerTractionStep)
