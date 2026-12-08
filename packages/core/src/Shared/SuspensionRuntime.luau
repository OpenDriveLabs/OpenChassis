--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Suspension = require(ReplicatedStorage.OpenChassis.Physics.Suspension)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("./TuneTypes")
local VehicleRig = require("./VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig
type SuspensionCornerTune = Suspension.SuspensionCornerTune
type CornerCalibration = Suspension.CornerCalibration
type CornerInput = Suspension.CornerInput
type CornerOutput = Suspension.CornerOutput

export type WheelCornerState = {
	part: BasePart,
	name: string,
	isFront: boolean,
	driven: boolean,
	canSteer: number,
	wheelRadiusMeters: number,
	wheelRadiusStuds: number,
	mountLocalPos: Vector3,
	designC0: CFrame,
	spinSign: number,
	motor: Motor6D?,
	tune: SuspensionCornerTune,
	calibration: CornerCalibration,
	input: CornerInput,
	output: CornerOutput,
	prevTravelMeters: number,
	currTravelMeters: number,
	steerAngleRad: number,
	spinAngleRad: number,
	contactPos: Vector3,
	contactNormal: Vector3,
	hitMaterial: Enum.Material,
}

export type SuspensionState = {
	rig: ResolvedRig,
	weightBrick: BasePart,
	raycastParams: RaycastParams,
	corners: { WheelCornerState },
	frontCount: number,
	rearCount: number,
	castStartMarginMeters: number,
	visualGripMu: number,
}

local SuspensionRuntime = {}

local function buildCornerTune(
	isFront: boolean,
	susCfg: TuneTypes.ShapecastSuspensionTune
): SuspensionCornerTune
	return {
		naturalFrequencyHz = if isFront then susCfg.FrontFrequencyHz else susCfg.RearFrequencyHz,
		dampingRatioBump = if isFront then susCfg.FrontDampingBump else susCfg.RearDampingBump,
		dampingRatioRebound = if isFront
			then susCfg.FrontDampingRebound
			else susCfg.RearDampingRebound,
		restLengthMeters = if isFront
			then susCfg.FrontRestLengthMeters
			else susCfg.RearRestLengthMeters,
		bumpStopRatio = susCfg.BumpStopRatio,
		bumpStopStiffnessRatio = susCfg.BumpStopStiffnessRatio,
	}
end

function SuspensionRuntime.create(
	rig: ResolvedRig,
	tune: VehicleTune,
	weightBrick: BasePart
): SuspensionState
	local frontCount = 0
	local rearCount = 0
	for _, wheel in rig.wheels do
		if VehicleRig.isFrontWheelName(wheel.Name) then
			frontCount += 1
		else
			rearCount += 1
		end
	end

	local gravityMs2 = if tune.GravComp > 0
		then Units.studsToMeters(tune.GravComp)
		else Units.studsToMeters(Workspace.Gravity)
	local frontMassKg, rearMassKg =
		Suspension.computeCornerMasses(tune.Weight, tune.WeightDist / 100, frontCount, rearCount)

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { rig.model }
	rayParams.IgnoreWater = true
	rayParams.RespectCanCollide = true

	local susCfg = tune.ShapecastSuspension
	local corners: { WheelCornerState } = {}
	for _, wheel in rig.wheels do
		local isFront = VehicleRig.isFrontWheelName(wheel.Name)
		local driven = ((tune.Config == "FWD" or tune.Config == "AWD") and isFront)
			or ((tune.Config == "RWD" or tune.Config == "AWD") and not isFront)
		local canSteer = if wheel:GetAttribute("SteerDisabled")
			then 1
			elseif isFront or tune.FWSteer ~= "None" then 2
			else 0

		local radiusAttr = wheel:GetAttribute("OpenChassisWheelRadiusM")
		local radiusM = if typeof(radiusAttr) == "number" and radiusAttr > 0
			then radiusAttr
			else Units.studsToMeters(wheel.Size.Y * 0.5)
		local radiusStuds = Units.metersToStuds(radiusM)

		local designLocalAttr = wheel:GetAttribute("OpenChassisDesignLocalPos")
		local designLocalPos = if typeof(designLocalAttr) == "Vector3"
			then designLocalAttr
			else weightBrick.CFrame:PointToObjectSpace(wheel.Position)

		local designC0Attr = wheel:GetAttribute("OpenChassisDesignC0")
		local designC0 = if typeof(designC0Attr) == "CFrame"
			then designC0Attr
			else rig.driveSeat.CFrame:ToObjectSpace(wheel.CFrame)

		local cornerTune = buildCornerTune(isFront, susCfg)
		local cornerMassKg = if isFront then frontMassKg else rearMassKg
		local cal = Suspension.calibrateCorner(cornerMassKg, cornerTune, gravityMs2)
		local designTravelM = cornerTune.restLengthMeters - cal.staticSagMeters
		local mountLocalPos = designLocalPos + Vector3.new(0, Units.metersToStuds(designTravelM), 0)

		local motorInst = wheel:FindFirstChild("WheelVisualMotor")
		local motor: Motor6D? = if motorInst ~= nil and motorInst:IsA("Motor6D")
			then motorInst
			else nil
		local spinSign = if designC0.RightVector:Dot(Vector3.xAxis) >= 0 then -1 else 1
		local initInput: CornerInput = {
			grounded = false,
			hitDistanceMeters = designTravelM,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}

		table.insert(corners, {
			part = wheel,
			name = wheel.Name,
			isFront = isFront,
			driven = driven,
			canSteer = canSteer,
			wheelRadiusMeters = radiusM,
			wheelRadiusStuds = radiusStuds,
			mountLocalPos = mountLocalPos,
			designC0 = designC0,
			spinSign = spinSign,
			motor = motor,
			tune = cornerTune,
			calibration = cal,
			input = initInput,
			output = Suspension.solveCorner(cal, cornerTune, initInput, 0),
			prevTravelMeters = designTravelM,
			currTravelMeters = designTravelM,
			steerAngleRad = 0,
			spinAngleRad = 0,
			contactPos = wheel.Position,
			contactNormal = Vector3.yAxis,
			hitMaterial = Enum.Material.Asphalt,
		})
	end

	return {
		rig = rig,
		weightBrick = weightBrick,
		raycastParams = rayParams,
		corners = corners,
		frontCount = frontCount,
		rearCount = rearCount,
		castStartMarginMeters = susCfg.CastStartMarginMeters,
		visualGripMu = susCfg.VisualGripMu,
	}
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
			corner.input.grounded = true
			corner.input.hitDistanceMeters = Units.studsToMeters(res.Distance) - marginM
			corner.input.compressionVelocityMs = -pointVelMs:Dot(normal)
			corner.input.surfaceNormalDotUp = normal:Dot(Vector3.yAxis)
			corner.contactPos, corner.contactNormal, corner.hitMaterial =
				contactPos, normal, res.Material
		else
			corner.input.grounded = false
			corner.input.hitDistanceMeters = corner.tune.restLengthMeters
			corner.input.compressionVelocityMs = 0
			corner.input.surfaceNormalDotUp = 1
		end

		Suspension.solveCornerInto(corner.calibration, corner.tune, corner.input, dt, corner.output)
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
			* corner.designC0
			* CFrame.Angles(0, -corner.steerAngleRad, 0)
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
		corner.output.grounded = false
		corner.output.normalForceN = 0
		corner.output.normalImpulseNs = 0
		if corner.motor ~= nil then
			corner.motor.C0 = corner.designC0
		end
	end
end

return table.freeze(SuspensionRuntime)
