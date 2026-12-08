--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")
local WeldUtils = require("./WeldUtils")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

local WheelRigBuilder = {}

local function setVisualOnlyPart(part: BasePart)
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function applyWheelAlignment(wheel: BasePart, tune: VehicleTune)
	if wheel.Name == "FL" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(tune.FCaster),
			math.rad(-tune.FToe),
			math.rad(tune.FCamber)
		)
	elseif wheel.Name == "FR" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(-tune.FCaster),
			math.rad(tune.FToe),
			math.rad(tune.FCamber)
		)
	elseif wheel.Name == "RL" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(tune.RCaster),
			math.rad(-tune.RToe),
			math.rad(tune.RCamber)
		)
	elseif wheel.Name == "RR" then
		wheel.CFrame *= CFrame.Angles(
			math.rad(-tune.RCaster),
			math.rad(tune.RToe),
			math.rad(tune.RCamber)
		)
	end
end

function WheelRigBuilder.buildWheel(rig: ResolvedRig, tune: VehicleTune, wheel: BasePart)
	local susGeom = wheel:FindFirstChild("SuspensionGeometry")
	if susGeom ~= nil then
		susGeom:Destroy()
	end

	setVisualOnlyPart(wheel)

	local savedOffsets: { { part: BasePart, offset: CFrame } } = {}
	for _, folderName in { "Parts", "WheelFixed", "Fixed" } do
		local folder = wheel:FindFirstChild(folderName)
		if folder ~= nil then
			for _, desc in folder:GetDescendants() do
				if desc:IsA("BasePart") then
					setVisualOnlyPart(desc)
					table.insert(
						savedOffsets,
						{ part = desc, offset = wheel.CFrame:ToObjectSpace(desc.CFrame) }
					)
				end
			end
		end
	end

	applyWheelAlignment(wheel, tune)
	for _, item in savedOffsets do
		item.part.CFrame = wheel.CFrame * item.offset
	end

	for _, folderName in { "Parts", "WheelFixed", "Fixed" } do
		local folder = wheel:FindFirstChild(folderName)
		if folder ~= nil then
			WeldUtils.modelWeld(folder, wheel)
		end
	end

	local susFixed = wheel:FindFirstChild("SuspensionFixed")
	if susFixed ~= nil then
		for _, desc in susFixed:GetDescendants() do
			if desc:IsA("BasePart") then
				setVisualOnlyPart(desc)
			end
		end
		WeldUtils.modelWeld(susFixed, rig.driveSeat)
	end

	local existingMotor = wheel:FindFirstChild("WheelVisualMotor")
	if existingMotor ~= nil then
		existingMotor:Destroy()
	end

	local designC0 = rig.driveSeat.CFrame:ToObjectSpace(wheel.CFrame)
	local motor = Instance.new("Motor6D")
	motor.Name = "WheelVisualMotor"
	motor.Part0 = rig.driveSeat
	motor.Part1 = wheel
	motor.C0 = designC0
	motor.C1 = CFrame.identity
	motor.Parent = wheel

	wheel:SetAttribute("OpenChassisWheelRadiusM", Units.studsToMeters(wheel.Size.Y * 0.5))
	wheel:SetAttribute("OpenChassisDesignC0", designC0)
end

return table.freeze(WheelRigBuilder)
