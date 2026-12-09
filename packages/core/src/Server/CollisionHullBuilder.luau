--!strict

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig

local HULL_NAME = "#CollisionHull"
local HULL_GROUP = "OpenChassisHull"
local CHAR_GROUP = "OpenChassisCharacter"
local CHAR_BOUND_ATTR = "OpenChassisCharGroupBound"

local CollisionHullBuilder = {}
local groupsInitialized = false

local function setCharPartGroup(inst: Instance)
	if inst:IsA("BasePart") and inst.CollisionGroup == "Default" then
		inst.CollisionGroup = CHAR_GROUP
	end
end

local function tagCharacter(character: Instance)
	for _, desc in character:GetDescendants() do
		setCharPartGroup(desc)
	end
	if character:GetAttribute(CHAR_BOUND_ATTR) ~= true then
		character:SetAttribute(CHAR_BOUND_ATTR, true)
		character.DescendantAdded:Connect(setCharPartGroup)
	end
end

local function bindPlayerCharacter(player: Player)
	if player.Character ~= nil then
		tagCharacter(player.Character)
	end
	player.CharacterAdded:Connect(tagCharacter)
end

local function ensureCollisionGroups()
	if groupsInitialized then
		return
	end
	groupsInitialized = true
	pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, HULL_GROUP)
	pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, CHAR_GROUP)
	pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, HULL_GROUP, CHAR_GROUP, false)
	for _, player in Players:GetPlayers() do
		bindPlayerCharacter(player)
	end
	Players.PlayerAdded:Connect(bindPlayerCharacter)
end

local function expandBoundsInSpace(
	part: BasePart,
	spaceCf: CFrame,
	minVec: Vector3,
	maxVec: Vector3
): (Vector3, Vector3)
	local relCf = spaceCf:ToObjectSpace(part.CFrame)
	local half = part.Size * 0.5
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local corner =
					relCf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
				minVec = minVec:Min(corner)
				maxVec = maxVec:Max(corner)
			end
		end
	end
	return minVec, maxVec
end

local function setContainerCanCollideFalse(root: Instance?)
	if root == nil then
		return
	end
	if root:IsA("BasePart") and root.Name ~= HULL_NAME then
		root.CanCollide = false
	end
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= HULL_NAME then
			desc.CanCollide = false
		end
	end
end

function CollisionHullBuilder.build(
	rig: ResolvedRig,
	tune: VehicleTune,
	weightBrick: BasePart
): BasePart
	ensureCollisionGroups()
	local existing = rig.body:FindFirstChild(HULL_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local spaceCf = weightBrick.CFrame
	local minVec = Vector3.new(math.huge, math.huge, math.huge)
	local maxVec = Vector3.new(-math.huge, -math.huge, -math.huge)
	local hasBodyBounds = false

	for _, desc in rig.body:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "#Weight" and desc.Name ~= HULL_NAME then
			minVec, maxVec = expandBoundsInSpace(desc, spaceCf, minVec, maxVec)
			hasBodyBounds = true
		end
	end
	if rig.misc ~= nil then
		for _, desc in rig.misc:GetDescendants() do
			if desc:IsA("BasePart") then
				minVec, maxVec = expandBoundsInSpace(desc, spaceCf, minVec, maxVec)
				hasBodyBounds = true
			end
		end
	end
	minVec, maxVec = expandBoundsInSpace(rig.driveSeat, spaceCf, minVec, maxVec)

	if not hasBodyBounds then
		local fallback = Vector3.new(
			Units.metersToStuds(tune.WeightBSize[1] / 1000),
			Units.metersToStuds(tune.WeightBSize[2] / 1000),
			Units.metersToStuds(tune.WeightBSize[3] / 1000)
		)
		minVec = -fallback * 0.5
		maxVec = fallback * 0.5
	end

	local minWheelBottomY = math.huge
	local maxWheelRadiusM = 0.34
	for _, wheel in rig.wheels do
		local localPos = spaceCf:PointToObjectSpace(wheel.Position)
		local radiusStuds = wheel.Size.Y * 0.5
		local wheelBottomY = localPos.Y - radiusStuds
		if wheelBottomY < minWheelBottomY then
			minWheelBottomY = wheelBottomY
		end
		local radiusM = Units.studsToMeters(radiusStuds)
		if radiusM > maxWheelRadiusM then
			maxWheelRadiusM = radiusM
		end
	end

	local clearanceM = math.max(0.32, 0.85 * maxWheelRadiusM)
	local clearanceStuds = Units.metersToStuds(clearanceM)
	local hullBottomY = if minWheelBottomY < math.huge
		then minWheelBottomY + clearanceStuds
		else minVec.Y
	local hullTopY = math.max(maxVec.Y, hullBottomY + Units.metersToStuds(0.75))

	local sizeX = math.max(maxVec.X - minVec.X, Units.metersToStuds(1.4))
	local sizeY = math.max(hullTopY - hullBottomY, Units.metersToStuds(0.6))
	local sizeZ = math.max(maxVec.Z - minVec.Z, Units.metersToStuds(2.6))
	local centerLocal = Vector3.new(
		(minVec.X + maxVec.X) * 0.5,
		(hullBottomY + hullTopY) * 0.5,
		(minVec.Z + maxVec.Z) * 0.5
	)

	setContainerCanCollideFalse(rig.body)
	setContainerCanCollideFalse(rig.misc)
	setContainerCanCollideFalse(rig.driveSeat)
	for _, desc in rig.model:GetDescendants() do
		if desc:IsA("Seat") or desc:IsA("VehicleSeat") then
			local seatPart = desc :: BasePart
			seatPart.CanCollide = false
			seatPart.CanTouch = true
		end
	end

	local hull = Instance.new("Part")
	hull.Name = HULL_NAME
	hull.Anchored = true
	hull.Massless = true
	hull.CanCollide = true
	hull.CanQuery = false
	hull.CanTouch = true
	hull.Transparency = 1
	hull.Color = Color3.fromRGB(0, 200, 255)
	hull.CollisionGroup = HULL_GROUP
	hull.CustomPhysicalProperties = PhysicalProperties.new(0.01, 0.45, 0.0, 1, 10)
	hull.Size = Vector3.new(sizeX, sizeY, sizeZ)
	hull.CFrame = spaceCf * CFrame.new(centerLocal)
	hull.Parent = rig.body

	return hull
end

export type SeatCharRestore = {
	storedMassless: { { part: BasePart, wasMassless: boolean } },
}

function CollisionHullBuilder.attachCharacterSafety(
	_hull: BasePart,
	character: Instance,
	state: SeatCharRestore
)
	ensureCollisionGroups()
	tagCharacter(character)
	if #state.storedMassless > 0 then
		return
	end
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") then
			table.insert(state.storedMassless, { part = desc, wasMassless = desc.Massless })
			desc.Massless = true
		end
	end
end

function CollisionHullBuilder.detachCharacterSafety(state: SeatCharRestore)
	for _, entry in state.storedMassless do
		if entry.part.Parent ~= nil then
			entry.part.Massless = entry.wasMassless
		end
	end
	table.clear(state.storedMassless)
end

return table.freeze(CollisionHullBuilder)
