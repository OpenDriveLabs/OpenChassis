--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Suspension = require(ReplicatedStorage.OpenChassis.Physics.Suspension)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local SuspensionCornerInit = require("./SuspensionCornerInit")
local TuneTypes = require("./TuneTypes")
local VehicleRig = require("./VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

export type WheelCornerState = SuspensionCornerInit.WheelCornerState
export type SuspensionState = SuspensionCornerInit.SuspensionState

local SuspensionRuntime = {}

local function applyAxleArb(
	left: WheelCornerState?,
	right: WheelCornerState?,
	arbStiffnessNm: number,
	dt: number
)
	if left == nil or right == nil or arbStiffnessNm <= 0 then
		return
	end
	if not left.output.grounded or not right.output.grounded then
		return
	end
	local fArb = Suspension.computeArbForceN(
		left.output.compressionMeters,
		right.output.compressionMeters,
		arbStiffnessNm
	)
	left.output.normalForceN = math.max(0, left.output.normalForceN + fArb)
	left.output.normalImpulseNs = left.output.normalForceN * dt
	right.output.normalForceN = math.max(0, right.output.normalForceN - fArb)
	right.output.normalImpulseNs = right.output.normalForceN * dt
end

function SuspensionRuntime.create(
	rig: ResolvedRig,
	tune: VehicleTune,
	weightBrick: BasePart
): SuspensionState
	return SuspensionCornerInit.createState(rig, tune, weightBrick)
end

function SuspensionRuntime.step(state: SuspensionState, dt: number)
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	local marginM = state.castStartMarginMeters
	local marginStuds = Units.metersToStuds(marginM)

	for _, corner in state.corners do
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local origin = mountWorld + up * marginStuds
		local castLenStuds = marginStuds + Units.metersToStuds(corner.tune.restLengthMeters)
		local res = Workspace:Spherecast(
			origin,
			corner.wheelRadiusStuds,
			-up * castLenStuds,
			state.raycastParams
		)

		corner.prevTravelMeters = corner.currTravelMeters
		if res ~= nil then
			local contactPos, normal = res.Position, res.Normal
			local pointVelMs = state.weightBrick:GetVelocityAtPosition(contactPos)
				* Units.METERS_PER_STUD
			local wetAttr = res.Instance:GetAttribute("Wetness")
			corner.input.grounded = true
			corner.input.hitDistanceMeters = Units.studsToMeters(res.Distance) - marginM
			corner.input.compressionVelocityMs = -pointVelMs:Dot(normal)
			corner.input.surfaceNormalDotUp = normal:Dot(Vector3.yAxis)
			corner.contactPos, corner.contactNormal, corner.hitMaterial =
				contactPos, normal, res.Material
			corner.hitWetness = if typeof(wetAttr) == "number" then math.clamp(wetAttr, 0, 1) else 0
		else
			corner.input.grounded = false
			corner.input.hitDistanceMeters = corner.tune.restLengthMeters
			corner.input.compressionVelocityMs = 0
			corner.input.surfaceNormalDotUp = 1
			corner.hitWetness = 0
		end

		Suspension.solveCornerInto(corner.calibration, corner.tune, corner.input, dt, corner.output)
		corner.camberRad = Suspension.computeDynamicCamberRad(
			corner.staticCamberDeg,
			corner.camberGainDegPerM,
			corner.output.compressionMeters,
			corner.calibration.staticSagMeters,
			corner.isLeft
		)
	end

	applyAxleArb(state.frontLeft, state.frontRight, state.frontArbStiffnessNm, dt)
	applyAxleArb(state.rearLeft, state.rearRight, state.rearArbStiffnessNm, dt)

	for _, corner in state.corners do
		if corner.output.normalImpulseNs > 0 then
			state.weightBrick:ApplyImpulseAtPosition(
				corner.contactNormal * (corner.output.normalImpulseNs * Units.FORCE_N_TO_ROBLOX),
				corner.contactPos
			)
		end
		corner.currTravelMeters = corner.output.wheelTravelMeters
	end
end

function SuspensionRuntime.stepParkedDamping(state: SuspensionState, dt: number)
	if dt <= 0 then
		return
	end
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	for _, corner in state.corners do
		if not corner.output.grounded or corner.output.normalForceN <= 0 then
			continue
		end
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local applyPos = mountWorld - up * Units.metersToStuds(corner.currTravelMeters)
		local vPointMs = state.weightBrick:GetVelocityAtPosition(applyPos) * Units.METERS_PER_STUD
		local normal = corner.contactNormal
		local vTang = vPointMs - normal * vPointMs:Dot(normal)
		local speedTang = vTang.Magnitude
		if speedTang > 1e-4 then
			local fStop = math.min(
				(corner.calibration.cornerMassKg * speedTang) / dt,
				state.visualGripMu * corner.output.normalForceN
			)
			state.weightBrick:ApplyImpulseAtPosition(
				-vTang.Unit * (fStop * dt * Units.FORCE_N_TO_ROBLOX),
				applyPos
			)
		end
	end
end

function SuspensionRuntime.updateVisualWheels(state: SuspensionState, alpha: number)
	local a = math.clamp(alpha, 0, 1)
	for _, corner in state.corners do
		local motor = corner.motor
		if motor == nil then
			continue
		end
		local travelM = corner.prevTravelMeters
			+ (corner.currTravelMeters - corner.prevTravelMeters) * a
		local designTravelM = corner.tune.restLengthMeters - corner.calibration.staticSagMeters
		local deltaYStuds = Units.metersToStuds(designTravelM - travelM)
		motor.C0 = CFrame.new(0, deltaYStuds, 0)
			* CFrame.new(corner.designC0.Position)
			* CFrame.Angles(0, -corner.steerAngleRad, 0)
			* CFrame.Angles(0, 0, -corner.camberRad)
			* corner.designC0.Rotation
			* CFrame.Angles(corner.spinSign * corner.spinAngleRad, 0, 0)
	end
end

function SuspensionRuntime.reset(state: SuspensionState)
	for _, corner in state.corners do
		local designTravelM = corner.tune.restLengthMeters - corner.calibration.staticSagMeters
		corner.prevTravelMeters = designTravelM
		corner.currTravelMeters = designTravelM
		corner.steerAngleRad = 0
		corner.spinAngleRad = 0
		corner.wheelOmegaRadSec = 0
		corner.slipRatio = 0
		corner.slipAngleRad = 0
		corner.hitWetness = 0
		corner.camberRad = Suspension.computeDynamicCamberRad(
			corner.staticCamberDeg,
			corner.camberGainDegPerM,
			corner.calibration.staticSagMeters,
			corner.calibration.staticSagMeters,
			corner.isLeft
		)
		corner.output.grounded = false
		corner.output.normalForceN = 0
		corner.output.normalImpulseNs = 0
		if corner.motor ~= nil then
			corner.motor.C0 = corner.designC0
		end
	end
end

return table.freeze(SuspensionRuntime)
