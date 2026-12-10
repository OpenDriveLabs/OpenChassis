--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ContactSolve = require(ReplicatedStorage.OpenChassis.Physics.ContactSolve)
local Suspension = require(ReplicatedStorage.OpenChassis.Physics.Suspension)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)
local WheelContact = require(ReplicatedStorage.OpenChassis.Physics.WheelContact)

local SuspensionCornerInit = require("./SuspensionCornerInit")
local TuneTypes = require("./TuneTypes")
local VehicleRig = require("./VehicleRig")
local WheelContactQuery = require("./WheelContactQuery")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

export type WheelCornerState = SuspensionCornerInit.WheelCornerState
export type SuspensionState = SuspensionCornerInit.SuspensionState

local SuspensionRuntime = {}

-- Scratch contact for queries that do not drive forces (initial sync, visual wheels).
local scratchContact = WheelContactQuery.newContact()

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
	fArb *= WheelContact.arbScale(left.output.supportWeight, right.output.supportWeight)
	local maxTransfer = if fArb >= 0 then right.output.normalForceN else left.output.normalForceN
	local clampedArb = math.clamp(fArb, -maxTransfer, maxTransfer)
	left.output.normalForceN = math.max(0, left.output.normalForceN + clampedArb)
	left.output.normalImpulseNs = left.output.normalForceN * dt
	right.output.normalForceN = math.max(0, right.output.normalForceN - clampedArb)
	right.output.normalImpulseNs = right.output.normalForceN * dt
end

function SuspensionRuntime.create(
	rig: ResolvedRig,
	tune: VehicleTune,
	weightBrick: BasePart
): SuspensionState
	return SuspensionCornerInit.createState(rig, tune, weightBrick)
end

function SuspensionRuntime.syncInitial(state: SuspensionState)
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	local marginM = state.castStartMarginMeters
	local marginStuds = Units.metersToStuds(marginM)

	for _, corner in state.corners do
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local origin = mountWorld + up * marginStuds
		local restLen = corner.tune.restLengthMeters
		WheelContactQuery.query(
			scratchContact,
			origin,
			corner.wheelRadiusStuds,
			up,
			corner.tune.restLengthMeters,
			marginM,
			state.raycastParams
		)
		local firstTravel = WheelContactQuery.firstSupportedTravel(scratchContact, restLen)
		local grounded = firstTravel < restLen
		local travelM = math.clamp(firstTravel, 0, restLen)
		corner.input.grounded = grounded
		corner.input.hitDistanceMeters = travelM
		corner.output.grounded = grounded
		corner.currTravelMeters = travelM
		corner.visualTravelMeters = travelM
		corner.output.wheelTravelMeters = travelM
	end
end

function SuspensionRuntime.step(state: SuspensionState, dt: number)
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	local marginM = state.castStartMarginMeters
	local marginStuds = Units.metersToStuds(marginM)

	for _, corner in state.corners do
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local origin = mountWorld + up * marginStuds
		local contact = corner.contact
		local params = state.raycastParams
		local count = WheelContactQuery.query(
			contact,
			origin,
			corner.wheelRadiusStuds,
			up,
			corner.tune.restLengthMeters,
			marginM,
			params
		)
		local pointVelMs = state.weightBrick:GetVelocityAtPosition(mountWorld)
			* Units.METERS_PER_STUD
		local compressionVelMs = -pointVelMs:Dot(up)
		local contactState, first = ContactSolve.solveCandidatesInto(
			corner.calibration,
			corner.tune,
			contact.candidates,
			count,
			compressionVelMs,
			dt,
			corner.output
		)
		contact.state, contact.first = contactState, first
		local res = if first > 0 then contact.results[first] else nil
		if res ~= nil then
			local wetAttr = res.Instance:GetAttribute("Wetness")
			corner.input.grounded = true
			corner.input.hitDistanceMeters = contact.candidates[first].hitDistanceMeters
			corner.input.compressionVelocityMs = compressionVelMs
			corner.input.surfaceNormalDotUp = contact.candidates[first].normalDotUp
			corner.contactNormal =
				WheelContactQuery.resolveSupportDirection(contact, origin, up, marginM, params)
			corner.hitMaterial = res.Material
			corner.hitWetness = if typeof(wetAttr) == "number" then math.clamp(wetAttr, 0, 1) else 0
		else
			corner.input.grounded = false
			corner.input.hitDistanceMeters = corner.tune.restLengthMeters
			corner.input.compressionVelocityMs = 0
			corner.input.surfaceNormalDotUp = 1
			corner.contactNormal = Vector3.yAxis
			contact.supportDirection = Vector3.yAxis
			corner.hitWetness = 0
		end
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
		if corner.output.normalForceN > 0 then
			-- Along the supporting face normal, never the edge-to-centre vector (spec §3.3).
			corner.susForce.Force = corner.contact.supportDirection
				* (corner.output.normalForceN * Units.FORCE_N_TO_ROBLOX)
		else
			corner.susForce.Force = Vector3.zero
		end
		corner.currTravelMeters = corner.output.wheelTravelMeters
	end
end

function SuspensionRuntime.stepParkedDamping(state: SuspensionState, dt: number)
	if dt <= 0 then
		return
	end
	state.aeroForce.Force = Vector3.zero
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	for _, corner in state.corners do
		if not corner.output.grounded or corner.output.normalForceN <= 0 then
			corner.tireForce.Force = Vector3.zero
			continue
		end
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local travelStuds = Units.metersToStuds(corner.currTravelMeters)
		local applyPos = mountWorld - up * travelStuds
		local vPointMs = state.weightBrick:GetVelocityAtPosition(applyPos) * Units.METERS_PER_STUD
		local normal = corner.contactNormal
		local vTang = vPointMs - normal * vPointMs:Dot(normal)
		local speedTang = vTang.Magnitude
		if speedTang > 1e-4 then
			local dtCap = math.max(dt, 1 / 60)
			local fStop = math.min(
				(corner.calibration.cornerMassKg * speedTang) / dtCap,
				state.visualGripMu * corner.output.normalForceN
			)
			corner.tireAttachment.Position = corner.mountLocalPos - Vector3.new(0, travelStuds, 0)
			corner.tireForce.Force = -vTang.Unit * (fStop * Units.FORCE_N_TO_ROBLOX)
		else
			corner.tireForce.Force = Vector3.zero
		end
	end
end

function SuspensionRuntime.clearDriveForces(state: SuspensionState)
	state.aeroForce.Force = Vector3.zero
	for _, corner in state.corners do
		corner.tireForce.Force = Vector3.zero
	end
end

function SuspensionRuntime.updateVisualWheels(state: SuspensionState, dtRender: number?)
	local safeDt = math.clamp(dtRender or (1 / 60), 0, 0.1)
	local smoothAlpha = 1 - math.exp(-25 * safeDt)
	local chassisCf = state.weightBrick.CFrame
	local up = chassisCf.UpVector
	local marginM = state.castStartMarginMeters
	local marginStuds = Units.metersToStuds(marginM)

	for _, corner in state.corners do
		local motor = corner.motor
		if motor == nil then
			continue
		end
		local restLen = corner.tune.restLengthMeters
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local origin = mountWorld + up * marginStuds
		WheelContactQuery.query(
			scratchContact,
			origin,
			corner.wheelRadiusStuds,
			up,
			corner.tune.restLengthMeters,
			marginM,
			state.raycastParams
		)
		local targetTravelM = math.clamp(
			WheelContactQuery.firstSupportedTravel(scratchContact, restLen),
			-WheelContact.OVER_TRAVEL_M,
			restLen
		)
		if targetTravelM < corner.visualTravelMeters then
			-- Immediate upward compression prevents ground penetration on drops and bumps.
			corner.visualTravelMeters = targetTravelM
		else
			local diff = targetTravelM - corner.visualTravelMeters
			if diff < 0.0005 then
				corner.visualTravelMeters = targetTravelM
			else
				corner.visualTravelMeters += diff * smoothAlpha
			end
		end
		if math.abs(corner.wheelOmegaRadSec) > 0.02 then
			corner.spinAngleRad = (corner.spinAngleRad + corner.wheelOmegaRadSec * safeDt)
				% Units.TWO_PI
		end
		local deltaYStuds =
			Units.metersToStuds(corner.designTravelMeters - corner.visualTravelMeters)
		local designPos = corner.designC0.Position
		local steerCf = if corner.steerAngleRad ~= 0
			then CFrame.Angles(0, -corner.steerAngleRad, 0)
			else CFrame.identity
		motor.C0 = CFrame.new(designPos.X, designPos.Y + deltaYStuds, designPos.Z)
			* steerCf
			* CFrame.Angles(0, 0, -corner.camberRad)
			* corner.designC0.Rotation
			* CFrame.Angles(corner.spinSign * corner.spinAngleRad, 0, 0)
	end
end

function SuspensionRuntime.reset(state: SuspensionState)
	SuspensionRuntime.clearDriveForces(state)
	for _, corner in state.corners do
		corner.susForce.Force = Vector3.zero
		local designTravelM = corner.designTravelMeters
		corner.currTravelMeters = designTravelM
		corner.visualTravelMeters = designTravelM
		corner.steerAngleRad = 0
		corner.spinAngleRad = 0
		corner.wheelOmegaRadSec = 0
		corner.slipRatio = 0
		corner.slipAngleRad = 0
		corner.absBrakeScale = 1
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
