--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Suspension = require(ReplicatedStorage.OpenChassis.Physics.Suspension)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("./TuneTypes")
local VehicleRig = require("./VehicleRig")
local WheelContactQuery = require("./WheelContactQuery")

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
	isLeft: boolean,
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
	designTravelMeters: number,
	currTravelMeters: number,
	visualTravelMeters: number,
	steerAngleRad: number,
	spinAngleRad: number,
	wheelOmegaRadSec: number,
	slipRatio: number,
	slipAngleRad: number,
	absBrakeScale: number,
	camberRad: number,
	staticCamberDeg: number,
	camberGainDegPerM: number,
	contactNormal: Vector3,
	contact: WheelContactQuery.Contact,
	hitMaterial: Enum.Material,
	hitWetness: number,
	susAttachment: Attachment,
	susForce: VectorForce,
	tireAttachment: Attachment,
	tireForce: VectorForce,
}

export type SuspensionState = {
	rig: ResolvedRig,
	weightBrick: BasePart,
	gravityMs2: number,
	aeroForce: VectorForce,
	raycastParams: RaycastParams,
	corners: { WheelCornerState },
	frontLeft: WheelCornerState?,
	frontRight: WheelCornerState?,
	rearLeft: WheelCornerState?,
	rearRight: WheelCornerState?,
	frontCount: number,
	rearCount: number,
	castStartMarginMeters: number,
	visualGripMu: number,
	frontArbStiffnessNm: number,
	rearArbStiffnessNm: number,
}

local SuspensionCornerInit = {}

local function ensureForce(
	parent: BasePart,
	attName: string,
	forceName: string,
	localPos: Vector3,
	atCom: boolean
): (Attachment, VectorForce)
	local existingAtt = parent:FindFirstChild(attName)
	local att: Attachment = if existingAtt ~= nil and existingAtt:IsA("Attachment")
		then existingAtt
		else Instance.new("Attachment")
	att.Name = attName
	att.Position = localPos
	att.Parent = parent

	local existingVf = parent:FindFirstChild(forceName)
	local vf: VectorForce = if existingVf ~= nil and existingVf:IsA("VectorForce")
		then existingVf
		else Instance.new("VectorForce")
	vf.Name = forceName
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.ApplyAtCenterOfMass = atCom
	vf.Attachment0 = att
	vf.Force = Vector3.zero
	vf.Enabled = true
	vf.Parent = parent
	return att, vf
end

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

function SuspensionCornerInit.createState(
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

	local rayParams = WheelContactQuery.newParams(rig.model)

	local susCfg = tune.ShapecastSuspension
	local arbCfg = tune.Simcade.arbCamber
	local corners: { WheelCornerState } = {}
	local frontLeft: WheelCornerState? = nil
	local frontRight: WheelCornerState? = nil
	local rearLeft: WheelCornerState? = nil
	local rearRight: WheelCornerState? = nil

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
		local isLeft = designLocalPos.X < 0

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
		local staticCamberDeg = if isFront
			then arbCfg.frontStaticCamberDeg
			else arbCfg.rearStaticCamberDeg
		local camberGainDegPerM = if isFront
			then arbCfg.frontCamberGainDegPerM
			else arbCfg.rearCamberGainDegPerM
		local susAtt, susVf = ensureForce(
			weightBrick,
			"#OC_SusAtt_" .. wheel.Name,
			"#OC_SusForce_" .. wheel.Name,
			mountLocalPos,
			false
		)
		local tireAtt, tireVf = ensureForce(
			weightBrick,
			"#OC_TireAtt_" .. wheel.Name,
			"#OC_TireForce_" .. wheel.Name,
			mountLocalPos,
			false
		)

		local corner: WheelCornerState = {
			part = wheel,
			name = wheel.Name,
			isFront = isFront,
			isLeft = isLeft,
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
			designTravelMeters = designTravelM,
			currTravelMeters = designTravelM,
			visualTravelMeters = designTravelM,
			steerAngleRad = 0,
			spinAngleRad = 0,
			wheelOmegaRadSec = 0,
			slipRatio = 0,
			slipAngleRad = 0,
			absBrakeScale = 1,
			camberRad = Suspension.computeDynamicCamberRad(
				staticCamberDeg,
				camberGainDegPerM,
				cal.staticSagMeters,
				cal.staticSagMeters,
				isLeft
			),
			staticCamberDeg = staticCamberDeg,
			camberGainDegPerM = camberGainDegPerM,
			contactNormal = Vector3.yAxis,
			contact = WheelContactQuery.newContact(),
			hitMaterial = Enum.Material.Asphalt,
			hitWetness = 0,
			susAttachment = susAtt,
			susForce = susVf,
			tireAttachment = tireAtt,
			tireForce = tireVf,
		}
		table.insert(corners, corner)

		frontLeft = if isFront and isLeft then corner else frontLeft
		frontRight = if isFront and not isLeft then corner else frontRight
		rearLeft = if not isFront and isLeft then corner else rearLeft
		rearRight = if not isFront and not isLeft then corner else rearRight
	end

	local _, aeroForce =
		ensureForce(weightBrick, "#OC_AeroAtt", "#OC_AeroForce", Vector3.zero, true)

	return {
		rig = rig,
		weightBrick = weightBrick,
		gravityMs2 = gravityMs2,
		aeroForce = aeroForce,
		raycastParams = rayParams,
		corners = corners,
		frontLeft = frontLeft,
		frontRight = frontRight,
		rearLeft = rearLeft,
		rearRight = rearRight,
		frontCount = frontCount,
		rearCount = rearCount,
		castStartMarginMeters = susCfg.CastStartMarginMeters,
		visualGripMu = susCfg.VisualGripMu,
		frontArbStiffnessNm = arbCfg.frontArbStiffnessNm,
		rearArbStiffnessNm = arbCfg.rearArbStiffnessNm,
	}
end

return table.freeze(SuspensionCornerInit)
