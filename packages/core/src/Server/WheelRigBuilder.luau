--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local SuspensionBuilder = require("./SuspensionBuilder")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")
local WeldUtils = require("./WeldUtils")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

local WheelRigBuilder = {}

local function createWheelMotors(wheel: BasePart, axleP: Part, tune: VehicleTune, isFront: boolean)
	local av = Instance.new("HingeConstraint")
	av.ActuatorType = Enum.ActuatorType.Motor
	av.Name = "#AV"
	av.AngularVelocity = 0
	av.MotorMaxTorque = 0
	local aa = Instance.new("Attachment")
	aa.Name = "AA"
	aa.Parent = axleP
	local ab = Instance.new("Attachment")
	ab.Name = "AB"
	ab.Parent = wheel
	av.Attachment0 = aa
	av.Attachment1 = ab
	av.Parent = wheel

	local bv = Instance.new("HingeConstraint")
	bv.ActuatorType = Enum.ActuatorType.Motor
	bv.Name = "#BV"
	bv.AngularVelocity = 0
	local ba = Instance.new("Attachment")
	ba.Name = "BA"
	ba.Parent = axleP
	local bb = Instance.new("Attachment")
	bb.Name = "BB"
	bb.Parent = wheel
	bv.Attachment0 = ba
	bv.Attachment1 = bb
	bv.Parent = wheel

	local pBrakeBase = Units.newtonsToRobloxForce(tune.PBrakeForce * Units.GRAVITY_EARTH_MS2)
	bv.MotorMaxTorque = pBrakeBase * (if isFront then tune.PBrakeBias else 1 - tune.PBrakeBias)

	if string.find(wheel.Name, "L") or wheel.Name == "R" or wheel.Name == "F" then
		aa.Orientation = Vector3.new(0, 180, 0)
		ab.Orientation = Vector3.new(0, 180, 0)
		ba.Orientation = Vector3.new(0, 180, 0)
		bb.Orientation = Vector3.new(0, 180, 0)
	end
end

local function applyWheelAlignment(wheel: BasePart, tune: VehicleTune, sign: number)
	if wheel.Name == "FL" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(sign * tune.FCaster),
			math.rad(-sign * tune.FToe),
			math.rad(sign * tune.FCamber)
		)
	elseif wheel.Name == "FR" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(-sign * tune.FCaster),
			math.rad(sign * tune.FToe),
			math.rad(sign * tune.FCamber)
		)
	elseif wheel.Name == "RL" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(sign * tune.RCaster),
			math.rad(-sign * tune.RToe),
			math.rad(sign * tune.RCamber)
		)
	elseif wheel.Name == "RR" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(-sign * tune.RCaster),
			math.rad(sign * tune.RToe),
			math.rad(sign * tune.RCamber)
		)
	end
end

local function buildSteerJoint(
	wheel: BasePart,
	arm: Part,
	base: Part,
	tune: VehicleTune,
	isFront: boolean
)
	local existingSteer = wheel:FindFirstChild("Steer")
	if existingSteer ~= nil then
		existingSteer:Destroy()
	end

	if isFront or tune.FWSteer ~= "None" then
		if tune.PowerSteeringType == "New" then
			local att0 = Instance.new("Attachment")
			att0.Name = "SteerAttach0"
			att0.Parent = arm
			local att1 = Instance.new("Attachment")
			att1.Name = "SteerAttach1"
			att1.Parent = base
			local steerAlign = Instance.new("AlignOrientation")
			steerAlign.Name = "Steer"
			steerAlign.Mode = Enum.OrientationAlignmentMode.TwoAttachment
			steerAlign.ReactionTorqueEnabled = true
			steerAlign.RigidityEnabled = true
			steerAlign.Attachment0 = att0
			steerAlign.Attachment1 = att1
			steerAlign.CFrame = wheel.CFrame
			steerAlign.Parent = arm
		else
			local steerGyro = Instance.new("BodyGyro")
			steerGyro.Name = "Steer"
			steerGyro.P = if isFront then tune.SteerP else tune.RSteerP
			steerGyro.D = if isFront then tune.SteerD else tune.RSteerD
			steerGyro.MaxTorque =
				Vector3.new(0, if isFront then tune.SteerMaxTorque else tune.RSteerMaxTorque, 0)
			steerGyro.CFrame = wheel.CFrame
			steerGyro.Parent = arm
		end
	end

	local steerOuter = (tune.LockToLock * 180) / tune.SteerRatio
	local steerInner = math.min(steerOuter - (steerOuter * (1 - tune.Ackerman)), steerOuter * 1.2)
	if not isFront then
		steerOuter = tune.RSteerOuter
		steerInner = tune.RSteerInner
	elseif tune.SteeringType == "Manual" then
		steerOuter = tune.SteerOuter
		steerInner = tune.SteerInner
	end

	local rotAtt0 = Instance.new("Attachment")
	rotAtt0.Name = "RotationAttachment0"
	rotAtt0.Position = Vector3.new(0, -tune.AxleSize / 2, 0)
	rotAtt0.Orientation = Vector3.new(0, 0, 90)
	rotAtt0.Parent = base
	local rotAtt1 = Instance.new("Attachment")
	rotAtt1.Name = "RotationAttachment1"
	rotAtt1.Position = Vector3.new(0, tune.AxleSize / 2, 0)
	rotAtt1.Orientation = Vector3.new(0, 0, 90)
	rotAtt1.Parent = arm

	local rotHinge = Instance.new("HingeConstraint")
	rotHinge.Name = "Rotate"
	rotHinge.LimitsEnabled = true
	rotHinge.UpperAngle = math.max(steerOuter, steerInner)
	rotHinge.LowerAngle = -rotHinge.UpperAngle
	rotHinge.Attachment0 = rotAtt0
	rotHinge.Attachment1 = rotAtt1
	rotHinge.Parent = base
end

function WheelRigBuilder.buildWheel(
	rig: ResolvedRig,
	tune: VehicleTune,
	wheel: BasePart,
	carCenter: CFrame
)
	local isFront = VehicleRig.isFrontWheelName(wheel.Name)
	local wheelWeightKg = if isFront then tune.FWheelWeight else tune.RWheelWeight
	local volume = math.pi * (wheel.Size.Y / 2) ^ 2 * wheel.Size.X
	local density = if volume > 0 then Units.kgToRmu(wheelWeightKg) / volume else 1
	local cpp = wheel.CurrentPhysicalProperties
	wheel.CustomPhysicalProperties = PhysicalProperties.new(
		density,
		cpp.Friction,
		cpp.Elasticity,
		cpp.FrictionWeight,
		cpp.ElasticityWeight
	)
	wheel.Massless = false

	local savedOffsets: { { part: BasePart, offset: CFrame } } = {}
	for _, folderName in { "Parts", "WheelFixed" } do
		local folder = wheel:FindFirstChild(folderName)
		if folder ~= nil then
			for _, desc in folder:GetDescendants() do
				if desc:IsA("BasePart") then
					table.insert(
						savedOffsets,
						{ part = desc, offset = wheel.CFrame:ToObjectSpace(desc.CFrame) }
					)
				end
			end
		end
	end

	applyWheelAlignment(wheel, tune, 1)
	for _, item in savedOffsets do
		item.part.CFrame = wheel.CFrame * item.offset
	end

	local arm = Instance.new("Part")
	arm.Name = "Arm"
	arm.Anchored = true
	arm.CanCollide = false
	arm.Size = Vector3.new(tune.AxleSize, tune.AxleSize, tune.AxleSize)
	arm.CFrame = wheel.CFrame
	arm.CustomPhysicalProperties =
		PhysicalProperties.new(math.clamp(tune.AxleDensity, 0.01, 100), 0, 0, 100, 100)
	arm.Transparency = 1
	arm.Parent = wheel

	local base = arm:Clone()
	base.Name = "Base"
	base.CFrame = arm.CFrame * CFrame.new(0, tune.AxleSize, 0)
	base.Parent = wheel

	local axle = arm:Clone()
	axle.Name = "Axle"
	axle.CFrame = wheel.CFrame * CFrame.new(wheel.Size.X / 2 + tune.AxleSize / 2, 0, 0)
	axle.Parent = wheel

	local axleP = arm:Clone()
	axleP.Name = "AxleP"
	axleP.CFrame = wheel.CFrame
	axleP.Parent = wheel
	WeldUtils.makeWeldConstraint(axleP, axle)

	SuspensionBuilder.build(rig, wheel, arm, base, tune, isFront, carCenter)

	if tune.FWSteer == "None" and not isFront then
		WeldUtils.makeWeldConstraint(base, axle)
	end
	WeldUtils.makeWeldConstraint(arm, axle)

	for _, pair in
		{
			{ name = "SuspensionFixed", target = rig.driveSeat :: BasePart },
			{ name = "WheelFixed", target = axle :: BasePart },
			{ name = "Fixed", target = arm :: BasePart },
			{ name = "Parts", target = wheel },
		}
	do
		local folder = wheel:FindFirstChild(pair.name)
		if folder ~= nil then
			WeldUtils.modelWeld(folder, pair.target)
		end
	end

	buildSteerJoint(wheel, arm, base, tune, isFront)
	createWheelMotors(wheel, axleP, tune, isFront)

	if wheel.Name == "FL" then
		wheel.CFrame *= CFrame.Angles(math.rad(-tune.FCaster), 0, 0)
	elseif wheel.Name == "FR" then
		wheel.CFrame *= CFrame.Angles(math.rad(tune.FCaster), 0, 0)
	elseif wheel.Name == "RL" then
		wheel.CFrame *= CFrame.Angles(math.rad(-tune.RCaster), 0, 0)
	elseif wheel.Name == "RR" then
		wheel.CFrame *= CFrame.Angles(math.rad(tune.RCaster), 0, 0)
	end
end

return table.freeze(WheelRigBuilder)
