--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")
local WeldUtils = require("./WeldUtils")
local WheelRigBuilder = require("./WheelRigBuilder")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

local INITIALIZED_ATTR = "OpenChassisInitialized"

local ChassisInitializer = {}

local function getTotalMassRmu(root: Instance): number
	local mass = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") and not descendant.Massless then
			mass += descendant.Mass
		end
	end
	return mass
end

local function createWeightBrick(rig: ResolvedRig, tune: VehicleTune)
	local currentMassRmu = getTotalMassRmu(rig.model)
	local targetMassRmu = Units.kgToRmu(tune.Weight)

	if currentMassRmu >= targetMassRmu then
		warn(
			string.format(
				"[OpenChassis] '%s' existing mass (%.2f RMU) exceeds target (%.2f RMU)",
				rig.model.Name,
				currentMassRmu,
				targetMassRmu
			)
		)
		return
	end

	local centerF = Vector3.zero
	local centerR = Vector3.zero
	local countF = 0
	local countR = 0
	for _, wheel in rig.wheels do
		if VehicleRig.isFrontWheelName(wheel.Name) then
			centerF += wheel.Position
			countF += 1
		else
			centerR += wheel.Position
			countR += 1
		end
	end

	local center = if countF > 0 and countR > 0
		then (centerR / countR):Lerp(centerF / countF, tune.WeightDist / 100)
		else rig.driveSeat.Position

	local weightBrick = Instance.new("Part")
	weightBrick.Name = "#Weight"
	weightBrick.Anchored = true
	weightBrick.CanCollide = false
	weightBrick.Color = Color3.new(0, 0, 0)
	weightBrick.Transparency = if tune.WBVisible then 0.75 else 1
	weightBrick.Size = Vector3.new(
		Units.metersToStuds(tune.WeightBSize[1] / 1000),
		Units.metersToStuds(tune.WeightBSize[2] / 1000),
		Units.metersToStuds(tune.WeightBSize[3] / 1000)
	)

	local volume = weightBrick.Size.X * weightBrick.Size.Y * weightBrick.Size.Z
	local density = if volume > 0 then (targetMassRmu - currentMassRmu) / volume else 1
	weightBrick.CustomPhysicalProperties =
		PhysicalProperties.new(math.clamp(density, 0.01, 100), 0, 0, 0, 0)
	weightBrick.CFrame = (rig.driveSeat.CFrame - rig.driveSeat.Position + center)
		* CFrame.new(0, tune.CGHeight, 0)
	weightBrick.Parent = rig.body
end

local function applyGravityComp(model: Model, gravComp: number)
	if gravComp <= 0 then
		return
	end
	for _, desc in model:GetDescendants() do
		if not desc:IsA("BasePart") or desc.Massless then
			continue
		end
		local att = desc:FindFirstChild("#GRAVCOMP_ATTACH")
		if att == nil then
			local newAtt = Instance.new("Attachment")
			newAtt.Name = "#GRAVCOMP_ATTACH"
			newAtt.Parent = desc
			att = newAtt
		end
		local vf = desc:FindFirstChild("#GRAVCOMP")
		if vf == nil then
			local newVf = Instance.new("VectorForce")
			newVf.Name = "#GRAVCOMP"
			newVf.RelativeTo = Enum.ActuatorRelativeTo.World
			newVf.ApplyAtCenterOfMass = true
			newVf.Attachment0 = att :: Attachment
			newVf.Force = Vector3.new(0, desc.Mass * (Workspace.Gravity - gravComp), 0)
			newVf.Enabled = true
			newVf.Parent = desc
		end
	end
end

local function createFlipController(driveSeat: VehicleSeat, flipType: TuneTypes.FlipType)
	local existing = driveSeat:FindFirstChild("Flip")
	if existing ~= nil then
		existing:Destroy()
	end
	if flipType == "New" then
		local flipAtt = Instance.new("Attachment")
		flipAtt.Name = "FlipAttachment"
		flipAtt.Axis = Vector3.new(0, 1, 0)
		flipAtt.Parent = driveSeat

		local align = Instance.new("AlignOrientation")
		align.Name = "Flip"
		align.Attachment0 = flipAtt
		align.AlignType = Enum.AlignType.PrimaryAxisParallel
		align.RigidityEnabled = true
		align.Enabled = false
		align.Mode = Enum.OrientationAlignmentMode.OneAttachment
		align.PrimaryAxis = Vector3.new(0, 1, 0)
		align.Parent = driveSeat
	else
		local gyro = Instance.new("BodyGyro")
		gyro.Name = "Flip"
		gyro.D = 0
		gyro.P = 0
		gyro.MaxTorque = Vector3.zero
		gyro.Parent = driveSeat
	end
end

local function connectSeatHandlers(
	rig: ResolvedRig,
	tune: VehicleTune,
	connections: { RBXScriptConnection }
)
	for _, desc in rig.model:GetDescendants() do
		if not (desc:IsA("VehicleSeat") or desc:IsA("Seat")) then
			continue
		end
		local storedMassless: { { part: BasePart, wasMassless: boolean } } = {}
		table.insert(
			connections,
			desc:GetPropertyChangedSignal("Occupant"):Connect(function()
				local occupant = desc.Occupant
				local character = if occupant ~= nil then occupant.Parent else nil
				if character ~= nil then
					for _, part in character:GetDescendants() do
						if part:IsA("BasePart") then
							table.insert(
								storedMassless,
								{ part = part, wasMassless = part.Massless }
							)
							part.Massless = true
						end
					end
				else
					for _, entry in storedMassless do
						if entry.part.Parent ~= nil then
							entry.part.Massless = entry.wasMassless
						end
					end
					table.clear(storedMassless)
				end
			end)
		)
	end

	local driveSeat = rig.driveSeat
	table.insert(
		connections,
		driveSeat.ChildAdded:Connect(function(child: Instance)
			if child.Name == "SeatWeld" and child:IsA("Weld") and child.Part1 ~= nil then
				local character = child.Part1.Parent
				local player = if character ~= nil
					then Players:GetPlayerFromCharacter(character)
					else nil
				if player == nil then
					return
				end
				WeldUtils.applySeatWeldOffset(child)
				driveSeat:SetNetworkOwner(player)
			end
		end)
	)

	table.insert(
		connections,
		driveSeat.ChildRemoved:Connect(function(child: Instance)
			if child.Name ~= "SeatWeld" or not child:IsA("Weld") or driveSeat.Parent == nil then
				return
			end
			local flip = driveSeat:FindFirstChild("Flip")
			if flip ~= nil then
				if flip:IsA("AlignOrientation") then
					flip.Enabled = false
				elseif flip:IsA("BodyGyro") then
					flip.MaxTorque = Vector3.zero
				end
			end

			local pBrakeBase =
				Units.newtonsToRobloxForce(tune.PBrakeForce * Units.GRAVITY_EARTH_MS2)
			for _, wheel in rig.wheels do
				local bv = wheel:FindFirstChild("#BV")
				if bv ~= nil and bv:IsA("HingeConstraint") and tune.ExitBrake then
					local isFront = VehicleRig.isFrontWheelName(wheel.Name)
					bv.MotorMaxTorque = pBrakeBase
						* (if isFront then tune.PBrakeBias else 1 - tune.PBrakeBias)
				end
				local av = wheel:FindFirstChild("#AV")
				if av ~= nil and av:IsA("HingeConstraint") then
					av.MotorMaxTorque = 0
					av.AngularVelocity = 0
				end
				local arm = wheel:FindFirstChild("Arm")
				local base = wheel:FindFirstChild("Base")
				local rotate = if base ~= nil then base:FindFirstChild("Rotate") else nil
				local steer = if arm ~= nil then arm:FindFirstChild("Steer") else nil
				if steer ~= nil and rotate ~= nil and rotate:IsA("HingeConstraint") then
					if steer:IsA("AlignOrientation") and steer.Attachment0 ~= nil then
						steer.Attachment0.Orientation = Vector3.new(0, -rotate.CurrentAngle, 0)
					elseif steer:IsA("BodyGyro") and base ~= nil and base:IsA("BasePart") then
						steer.CFrame = base.CFrame
							* CFrame.Angles(0, math.rad(rotate.CurrentAngle), 0)
					end
				end
			end
		end)
	)
end

function ChassisInitializer.initialize(rig: ResolvedRig, tune: VehicleTune): () -> ()
	if rig.model:GetAttribute(INITIALIZED_ATTR) == true then
		return function() end
	end

	local connections: { RBXScriptConnection } = {}
	rig.driveSeat.Disabled = true

	if tune.LoadDelay > 0 then
		task.wait(tune.LoadDelay)
	end

	for _, desc in rig.model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Massless = true
		end
	end

	local carCenter = VehicleRig.computeCenter(rig.wheels)
	for _, wheel in rig.wheels do
		WheelRigBuilder.buildWheel(rig, tune, wheel, carCenter)
	end

	createWeightBrick(rig, tune)
	applyGravityComp(rig.model, tune.GravComp)
	createFlipController(rig.driveSeat, tune.FlipType)

	WeldUtils.modelWeld(rig.body, rig.driveSeat)
	if rig.misc ~= nil then
		WeldUtils.modelWeld(rig.misc, rig.driveSeat)
	end
	WeldUtils.unanchorModel(rig.model)

	connectSeatHandlers(rig, tune, connections)

	rig.driveSeat.Disabled = false
	rig.model:SetAttribute(INITIALIZED_ATTR, true)

	return function()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
	end
end

return table.freeze(ChassisInitializer)
