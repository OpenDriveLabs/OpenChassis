--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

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
		Vector3.new(4, 0.2, 6),
		CFrame.new(m(posMeters.X), m(posMeters.Y), m(posMeters.Z))
			* CFrame.Angles(0, math.rad(yawDeg), 0),
		Enum.Material.Neon,
		Color3.fromRGB(45, 175, 255),
		nil
	)
	pad.CanCollide = false
	pad.Transparency = 0.65
end

local function buildStraightAndMarkers(track: Folder, pads: Folder)
	createPart(
		track,
		"MainStraight",
		Vector3.new(24, 1, 1000),
		CFrame.new(0, m(-0.5), m(-500)),
		Enum.Material.Asphalt,
		Color3.fromRGB(48, 48, 52),
		0
	)
	for dist = 100, 1000, 100 do
		createPart(
			track,
			string.format("Marker_%dm", dist),
			Vector3.new(0.4, 2, 0.4),
			CFrame.new(m(12.5), m(1), m(-dist)),
			Enum.Material.Metal,
			Color3.fromRGB(235, 195, 50),
			nil
		)
	end
	createSpawnPad(pads, "DefaultPad", Vector3.new(0, 0.1, -15), 0)
	createSpawnPad(pads, "DropPad", Vector3.new(0, 1.1, -30), 0)
	createSpawnPad(pads, "StraightPad", Vector3.new(0, 0.1, -60), 0)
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
			Vector3.new(14, 1, 20),
			CFrame.new(m(spec.xMeters), m(-0.5), m(-20)),
			Enum.Material.Asphalt,
			Color3.fromRGB(54, 54, 58),
			0
		)
		createPart(
			track,
			spec.name,
			Vector3.new(14, 1, lenM),
			CFrame.new(m(spec.xMeters), m(riseM * 0.5 - 0.5), m(-30 - runM * 0.5))
				* CFrame.Angles(rad, 0, 0),
			Enum.Material.Asphalt,
			spec.color,
			0
		)
	end
	createSpawnPad(pads, "Slope15Pad", Vector3.new(32, 0.1, -15), 0)
end

local function buildBumpField(track: Folder, pads: Folder)
	createPart(
		track,
		"BumpFieldDeck",
		Vector3.new(26, 1, 80),
		CFrame.new(m(-36), m(-0.5), m(-50)),
		Enum.Material.Asphalt,
		Color3.fromRGB(52, 52, 56),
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
				CFrame.new(m(laneX), m(heightM * 0.5), m(zMeters)),
				Enum.Material.Concrete,
				Color3.fromRGB(220, 170, 55),
				0
			)
		end
	end
	createSpawnPad(pads, "BumpPad", Vector3.new(-36, 0.1, -18), 0)
end

local function buildSkidpadAndMaterials(track: Folder, pads: Folder)
	createPart(
		track,
		"Skidpad",
		Vector3.new(120, 1, 120),
		CFrame.new(m(-120), m(-0.5), m(-120)),
		Enum.Material.Asphalt,
		Color3.fromRGB(44, 46, 50),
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
			CFrame.new(m(px), m(0.4), m(pz)),
			Enum.Material.Neon,
			Color3.fromRGB(255, 110, 40),
			nil
		)
	end
	createSpawnPad(pads, "SkidpadPad", Vector3.new(-120, 0.1, -90), 90)

	local strips = Instance.new("Folder")
	strips.Name = "MaterialStrips"
	strips.Parent = track

	local surfaceDefs = {
		{
			name = "AsphaltDry",
			mat = Enum.Material.Asphalt,
			wetness = 0,
			color = Color3.fromRGB(50, 50, 54),
		},
		{
			name = "AsphaltWet",
			mat = Enum.Material.Asphalt,
			wetness = 1.0,
			color = Color3.fromRGB(30, 34, 42),
		},
		{
			name = "Grass",
			mat = Enum.Material.Grass,
			wetness = 0.2,
			color = Color3.fromRGB(68, 130, 62),
		},
		{
			name = "Ice",
			mat = Enum.Material.Ice,
			wetness = 0.5,
			color = Color3.fromRGB(165, 215, 245),
		},
		{
			name = "Sand",
			mat = Enum.Material.Sand,
			wetness = 0,
			color = Color3.fromRGB(215, 192, 132),
		},
		{
			name = "Mud",
			mat = Enum.Material.Mud,
			wetness = 0.8,
			color = Color3.fromRGB(88, 66, 48),
		},
	}
	for idx, def in surfaceDefs do
		local xMeters = 72 + (idx - 1) * 11
		createPart(
			strips,
			def.name,
			Vector3.new(10, 1, 200),
			CFrame.new(m(xMeters), m(-0.5), m(-100)),
			def.mat,
			def.color,
			def.wetness
		)
	end
end

function TestTrackBuilder.ensureBuilt(): Folder
	local existing = Workspace:FindFirstChild("TestTrack")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end

	local track = Instance.new("Folder")
	track.Name = "TestTrack"

	local pads = Instance.new("Folder")
	pads.Name = "SpawnPads"
	pads.Parent = track

	buildStraightAndMarkers(track, pads)
	buildRamps(track, pads)
	buildBumpField(track, pads)
	buildSkidpadAndMaterials(track, pads)

	track.Parent = Workspace
	return track
end

return table.freeze(TestTrackBuilder)
