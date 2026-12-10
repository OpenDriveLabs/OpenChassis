--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local InfiniteGround = require(script.Parent.InfiniteGround)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)

local DECK_THICKNESS_M = 0.4
local DECK_CENTER_Y_M = -0.18 -- top surface sits cleanly at +0.02 m above Y=0 infinite tiles

local TestTrackBuilder = {}

local function m(meters: number): number
	return Units.metersToStuds(meters)
end

local function createPart(
	parent: Instance,
	name: string,
	sizeMeters: Vector3,
	cframeStuds: CFrame,
	material: Enum.Material,
	color: Color3,
	wetness: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.Material = material
	part.Color = color
	part.Size = Vector3.new(m(sizeMeters.X), m(sizeMeters.Y), m(sizeMeters.Z))
	part.CFrame = cframeStuds
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if wetness ~= nil then
		part:SetAttribute("Wetness", wetness)
	end
	part.Parent = parent
	return part
end

local function createSpawnPad(parent: Instance, name: string, posMeters: Vector3, yawDeg: number)
	local pad = createPart(
		parent,
		name,
		Vector3.new(4, 0.08, 6),
		CFrame.new(m(posMeters.X), m(posMeters.Y), m(posMeters.Z))
			* CFrame.Angles(0, math.rad(yawDeg), 0),
		Enum.Material.Neon,
		Color3.fromRGB(45, 175, 255),
		nil
	)
	pad.CanCollide = false
	pad.Transparency = 0.7
end

local function buildStraightAndMarkers(track: Folder, pads: Folder)
	-- Split 1000 m straight into two 500 m segments (< 2048 stud Roblox Part limit)
	createPart(
		track,
		"MainStraight_0_500m",
		Vector3.new(24, DECK_THICKNESS_M, 500),
		CFrame.new(0, m(DECK_CENTER_Y_M), m(-250)),
		Enum.Material.Asphalt,
		Color3.fromRGB(52, 54, 58),
		0
	)
	createPart(
		track,
		"MainStraight_500_1000m",
		Vector3.new(24, DECK_THICKNESS_M, 500),
		CFrame.new(0, m(DECK_CENTER_Y_M), m(-750)),
		Enum.Material.Asphalt,
		Color3.fromRGB(52, 54, 58),
		0
	)
	for dist = 100, 1000, 100 do
		createPart(
			track,
			string.format("Marker_%dm", dist),
			Vector3.new(0.4, 2, 0.4),
			CFrame.new(m(12.5), m(1.02), m(-dist)),
			Enum.Material.Metal,
			Color3.fromRGB(235, 195, 50),
			nil
		)
	end
	createSpawnPad(pads, "DefaultPad", Vector3.new(0, 0.06, -15), 0)
	createSpawnPad(pads, "DropPad", Vector3.new(0, 1.06, -30), 0)
	createSpawnPad(pads, "StraightPad", Vector3.new(0, 0.06, -60), 0)
end

local function buildRamps(track: Folder, pads: Folder)
	local rampSpecs = {
		{ name = "Ramp15", angleDeg = 15, xMeters = 32, color = Color3.fromRGB(72, 76, 84) },
		{ name = "Ramp30", angleDeg = 30, xMeters = 52, color = Color3.fromRGB(88, 74, 70) },
	}
	for _, spec in rampSpecs do
		local rad = math.rad(spec.angleDeg)
		local lenM = 40
		local riseM = math.sin(rad) * lenM
		local runM = math.cos(rad) * lenM
		createPart(
			track,
			spec.name .. "_Apron",
			Vector3.new(14, DECK_THICKNESS_M, 20),
			CFrame.new(m(spec.xMeters), m(DECK_CENTER_Y_M), m(-20)),
			Enum.Material.Asphalt,
			Color3.fromRGB(56, 58, 62),
			0
		)
		createPart(
			track,
			spec.name,
			Vector3.new(14, DECK_THICKNESS_M, lenM),
			CFrame.new(m(spec.xMeters), m(riseM * 0.5 - 0.18), m(-30 - runM * 0.5))
				* CFrame.Angles(rad, 0, 0),
			Enum.Material.Asphalt,
			spec.color,
			0
		)
	end
	createSpawnPad(pads, "Slope15Pad", Vector3.new(32, 0.06, -15), 0)
end

local function buildBumpField(track: Folder, pads: Folder)
	createPart(
		track,
		"BumpFieldDeck",
		Vector3.new(26, DECK_THICKNESS_M, 80),
		CFrame.new(m(-36), m(DECK_CENTER_Y_M), m(-50)),
		Enum.Material.Asphalt,
		Color3.fromRGB(54, 56, 60),
		0
	)
	local heights = { 0.05, 0.10, 0.20 }
	for laneIdx, heightM in heights do
		local laneX = -44 + (laneIdx - 1) * 8
		for bumpIdx = 1, 6 do
			local zMeters = -30 - bumpIdx * 4
			createPart(
				track,
				string.format("Bump_%dcm_%d", math.floor(heightM * 100), bumpIdx),
				Vector3.new(6, heightM, 0.6),
				CFrame.new(m(laneX), m(0.02 + heightM * 0.5), m(zMeters)),
				Enum.Material.Concrete,
				Color3.fromRGB(220, 170, 55),
				0
			)
		end
	end
	createSpawnPad(pads, "BumpPad", Vector3.new(-36, 0.06, -18), 0)
end

local function buildSkidpadAndMaterials(track: Folder, pads: Folder)
	createPart(
		track,
		"Skidpad",
		Vector3.new(120, DECK_THICKNESS_M, 120),
		CFrame.new(m(-120), m(DECK_CENTER_Y_M), m(-120)),
		Enum.Material.Asphalt,
		Color3.fromRGB(48, 50, 54),
		0
	)
	for i = 0, 15 do
		local theta = (i / 16) * math.pi * 2
		local px = -120 + math.cos(theta) * 50
		local pz = -120 + math.sin(theta) * 50
		createPart(
			track,
			string.format("SkidpadCone_%d", i + 1),
			Vector3.new(0.6, 0.8, 0.6),
			CFrame.new(m(px), m(0.42), m(pz)),
			Enum.Material.Neon,
			Color3.fromRGB(255, 110, 40),
			nil
		)
	end
	createSpawnPad(pads, "SkidpadPad", Vector3.new(-120, 0.06, -90), 90)

	local strips = Instance.new("Folder")
	strips.Name = "MaterialStrips"
	strips.Parent = track

	local surfaceDefs = {
		{ name = "AsphaltDry", mat = Enum.Material.Asphalt, wetness = 0, c = { 54, 56, 60 } },
		{ name = "AsphaltWet", mat = Enum.Material.Asphalt, wetness = 1.0, c = { 30, 34, 42 } },
		{ name = "Grass", mat = Enum.Material.Grass, wetness = 0.2, c = { 68, 130, 62 } },
		{ name = "Ice", mat = Enum.Material.Ice, wetness = 0.5, c = { 165, 215, 245 } },
		{ name = "Sand", mat = Enum.Material.Sand, wetness = 0, c = { 215, 192, 132 } },
		{ name = "Mud", mat = Enum.Material.Mud, wetness = 0.8, c = { 88, 66, 48 } },
	}
	for idx, def in surfaceDefs do
		local xMeters = 72 + (idx - 1) * 11
		createPart(
			strips,
			def.name,
			Vector3.new(10, DECK_THICKNESS_M, 200),
			CFrame.new(m(xMeters), m(DECK_CENTER_Y_M), m(-100)),
			def.mat,
			Color3.fromRGB(def.c[1], def.c[2], def.c[3]),
			def.wetness
		)
	end
	createSpawnPad(pads, "DryStripPad", Vector3.new(72, 0.06, -15), 0)
	createSpawnPad(pads, "IceStripPad", Vector3.new(105, 0.06, -15), 0)

	createPart(
		track,
		"ImpactWallDeck",
		Vector3.new(20, DECK_THICKNESS_M, 130),
		CFrame.new(m(160), m(DECK_CENTER_Y_M), m(-80)),
		Enum.Material.Asphalt,
		Color3.fromRGB(52, 54, 58),
		0
	)
	createPart(
		track,
		"ImpactWall",
		Vector3.new(20, 4, 2),
		CFrame.new(m(160), m(2.02), m(-140)),
		Enum.Material.Concrete,
		Color3.fromRGB(200, 65, 55),
		nil
	)
	createSpawnPad(pads, "WallImpactPad", Vector3.new(160, 0.06, -105), 0)
end

function TestTrackBuilder.computePadCFrame(
	car: Model,
	padName: string,
	extraHeightMeters: number?
): CFrame?
	local track = Workspace:FindFirstChild("TestTrack")
	local pads = if track ~= nil then track:FindFirstChild("SpawnPads") else nil
	local pad = if pads ~= nil then pads:FindFirstChild(padName) else nil
	if pad == nil or not pad:IsA("BasePart") then
		return nil
	end

	local pivot = car:GetPivot()
	local bbCenter, bbSize = car:GetBoundingBox()
	local pivotAboveBottom = pivot.Position.Y - (bbCenter.Position.Y - bbSize.Y * 0.5)
	local liftStuds = math.max(pivotAboveBottom, m(0.5)) + m(0.02 + (extraHeightMeters or 0))
	return CFrame.new(pad.Position + Vector3.new(0, liftStuds, 0)) * pad.CFrame.Rotation
end

function TestTrackBuilder.placeVehicleOnPad(
	car: Model,
	padName: string,
	extraHeightMeters: number?
): boolean
	local targetCf = TestTrackBuilder.computePadCFrame(car, padName, extraHeightMeters)
	if targetCf == nil then
		return false
	end

	for _, desc in car:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.AssemblyLinearVelocity = Vector3.zero
			desc.AssemblyAngularVelocity = Vector3.zero
		end
	end

	car:PivotTo(targetCf)
	return true
end

function TestTrackBuilder.ensureBuilt(): Folder
	local existing = Workspace:FindFirstChild("TestTrack")
	if existing ~= nil and existing:IsA("Folder") then
		InfiniteGround.ensureBuilt(existing)
		return existing
	end

	local track = Instance.new("Folder")
	track.Name = "TestTrack"

	InfiniteGround.ensureBuilt(track)

	local pads = Instance.new("Folder")
	pads.Name = "SpawnPads"
	pads.Parent = track

	buildStraightAndMarkers(track, pads)
	buildRamps(track, pads)
	buildBumpField(track, pads)
	buildSkidpadAndMaterials(track, pads)
	ObstacleTrackBuilder.build(track, pads)

	track.Parent = Workspace
	return track
end

return table.freeze(TestTrackBuilder)
