--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")
local WeldUtils = require("./WeldUtils")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

local SuspensionBuilder = {}

local function configureSpringProps(
	spring: SpringConstraint,
	tune: VehicleTune,
	isFront: boolean,
	swayBar: SpringConstraint?
)
	spring.LimitsEnabled = true
	spring.Visible = tune.SpringsVisible
	spring.Radius = tune.SusRadius
	spring.Thickness = tune.SusThickness
	spring.Color = BrickColor.new(tune.SusColor :: any)
	spring.Coils = tune.SusCoilCount

	if isFront then
		spring.Damping = Units.thousandsKgSToRobloxDamping(tune.FSusDamping)
		spring.Stiffness = Units.kgfMmToRobloxStiffness(tune.FSusStiffness)
		spring.FreeLength = tune.FSusLength + tune.FPreCompress
		spring.MaxLength = tune.FSusLength + tune.FExtensionLim
		spring.MinLength = tune.FSusLength - tune.FCompressLim
		if swayBar ~= nil then
			swayBar.Stiffness = Units.kgfMmToRobloxStiffness(tune.FSwayBar)
		end
	else
		spring.Damping = Units.thousandsKgSToRobloxDamping(tune.RSusDamping)
		spring.Stiffness = Units.kgfMmToRobloxStiffness(tune.RSusStiffness)
		spring.FreeLength = tune.RSusLength + tune.RPreCompress
		spring.MaxLength = tune.RSusLength + tune.RExtensionLim
		spring.MinLength = tune.RSusLength - tune.RCompressLim
		if swayBar ~= nil then
			swayBar.Stiffness = Units.kgfMmToRobloxStiffness(tune.RSwayBar)
		end
	end
end

local function buildLegacySuspension(
	wheel: BasePart,
	arm: Part,
	base: Part,
	driveSeat: VehicleSeat,
	tune: VehicleTune,
	isFront: boolean
)
	local boneLen = if isFront then tune.FWsBoneLen else tune.RWsBoneLen
	local boneAng = math.rad(if isFront then tune.FWsBoneAngle else tune.RWsBoneAngle)
	local susLen = if isFront then tune.FSusLength else tune.RSusLength
	local susAng = math.rad(if isFront then tune.FSusAngle else tune.RSusAngle)
	local aOff = if isFront then tune.FAnchorOffset else tune.RAnchorOffset
	local sOff = if isFront then tune.FSpringOffset else tune.RSpringOffset

	local distX = boneLen * math.cos(boneAng)
	local distY = boneLen * math.sin(boneAng)
	local slX = susLen * math.cos(susAng)
	local slY = susLen * math.sin(susAng)

	local legacyCFrame = wheel.CFrame * CFrame.Angles(math.rad(90), 0, math.rad(90))
	local sa = arm:Clone()
	sa.Name = "#SA"
	sa.CFrame = legacyCFrame
		* CFrame.new(tune.AxleSize / 2, -distX, -distY)
		* CFrame.new(aOff[3], aOff[1], -aOff[2])
		* CFrame.Angles(-math.pi / 2, -math.pi / 2, 0)
	sa.Parent = wheel

	local sb = sa:Clone()
	sb.Name = "#SB"
	sb.CFrame = sa.CFrame * CFrame.new(0, 0, tune.AxleSize)
	sb.Parent = wheel

	local sf1 = Instance.new("Attachment")
	sf1.Name = "SAtt"
	sf1.Parent = sa
	local sf2 = sf1:Clone()
	sf2.Parent = sb

	local zSign = if wheel.Name == "FL" or wheel.Name == "RL" then 1 else -1
	sf1.Position = Vector3.new(
		distX - slX + sOff[1],
		-distY + slY + sOff[2],
		tune.AxleSize / 2 + zSign * sOff[3]
	)
	sf2.Position =
		Vector3.new(distX + sOff[1], -distY + sOff[2], -tune.AxleSize / 2 + zSign * sOff[3])

	local sp = Instance.new("SpringConstraint")
	sp.Name = "Spring"
	sp.Attachment0 = sf1
	sp.Attachment1 = sf2
	sp.Parent = wheel
	configureSpringProps(sp, tune, isFront, nil)

	WeldUtils.makeWeldConstraint(driveSeat, sa)
	WeldUtils.makeWeldConstraint(sb, base)
end

function SuspensionBuilder.build(
	rig: ResolvedRig,
	wheel: BasePart,
	arm: Part,
	base: Part,
	tune: VehicleTune,
	isFront: boolean,
	carCenter: CFrame
)
	local susGeom = wheel:FindFirstChild("SuspensionGeometry")
	if not tune.SuspensionEnabled then
		if susGeom ~= nil then
			susGeom:ClearAllChildren()
		end
		WeldUtils.makeWeldConstraint(rig.driveSeat, base)
		return
	end

	if susGeom == nil then
		buildLegacySuspension(wheel, arm, base, rig.driveSeat, tune, isFront)
		return
	end

	for _, desc in susGeom:GetDescendants() do
		if desc.Name == "Weld" then
			if desc:IsA("BasePart") then
				WeldUtils.makeWeldConstraint(desc, rig.driveSeat)
			elseif desc:IsA("Model") then
				WeldUtils.modelWeld(desc, rig.driveSeat)
			end
		end
	end

	local hub = susGeom:FindFirstChild("Hub")
	if hub ~= nil and hub:IsA("BasePart") then
		WeldUtils.makeWeldConstraint(hub, base)
	end
	local springTop = susGeom:FindFirstChild("SpringTop")
	if springTop ~= nil and springTop:IsA("BasePart") then
		WeldUtils.makeWeldConstraint(springTop, rig.driveSeat)
	end

	for _, desc in susGeom:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CustomPhysicalProperties = PhysicalProperties.new(
				math.clamp(tune.CustomSuspensionDensity, 0.01, 100),
				0,
				0,
				0,
				0
			)
			if tune.CustomSuspensionDensity <= 0 then
				desc.Massless = true
			end
			desc.Transparency = if tune.SusVisible then 0.5 else 1
		elseif desc:IsA("Constraint") then
			desc.Visible = tune.SusVisible
		end
	end

	local swayBarInst = susGeom:FindFirstChild("SwayBar")
	local swayBar: SpringConstraint? = if swayBarInst ~= nil
			and swayBarInst:IsA("SpringConstraint")
		then swayBarInst
		else nil
	if swayBar ~= nil and swayBar.Attachment0 ~= nil and swayBar.Attachment1 ~= nil then
		local p0 = swayBar.Attachment0.Parent
		local p1 = swayBar.Attachment1.Parent
		if p0 ~= nil and p0:IsA("BasePart") and p1 ~= nil and p1:IsA("BasePart") then
			swayBar.Attachment0.Position =
				Vector3.new(p0.CFrame:ToObjectSpace(carCenter).Position.X - 0.05, 0, 0)
			swayBar.Attachment1.Position =
				Vector3.new(p1.CFrame:ToObjectSpace(carCenter).Position.X - 0.05, 0, 0)
		end
		swayBar.Damping = 20
		swayBar.FreeLength = 0.1
	end

	local springInst = susGeom:FindFirstChild("Spring")
	if springInst ~= nil and springInst:IsA("SpringConstraint") then
		configureSpringProps(springInst, tune, isFront, swayBar)
	end
end

return table.freeze(SuspensionBuilder)
