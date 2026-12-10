--!strict
-- Obstacle lanes for the wheel-contact scenarios (docs/specs/wheel-contact-edge-force.md §5.3):
-- 0.20 m and 0.30 m plateaus, a 1.18 m wall and a flat control lane. Every obstacle's near face
-- sits at z = FACE_Z_M; a car spawned on a lane pad drives toward -Z into it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local ObstacleTrackBuilder = {}

ObstacleTrackBuilder.FACE_Z_M = -50
ObstacleTrackBuilder.PAD_Z_M = -40

export type Lane = { name: string, x: number, height: number, depth: number, width: number }

ObstacleTrackBuilder.LANES = table.freeze({
	{ name = "EdgeStep20", x = 220, height = 0.20, depth = 3.0, width = 4.0 },
	{ name = "EdgeStep30", x = 228, height = 0.30, depth = 3.0, width = 4.0 },
	{ name = "EdgeWall", x = 236, height = 1.18, depth = 1.0, width = 6.0 },
	{ name = "EdgeFlat", x = 244, height = 0, depth = 0, width = 0 },
} :: { Lane })

local function m(meters: number): number
	return Units.metersToStuds(meters)
end

local function block(
	parent: Instance,
	name: string,
	size: Vector3,
	centre: Vector3,
	color: Color3
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.Material = Enum.Material.Concrete
	part.Color = color
	part.Size = Vector3.new(m(size.X), m(size.Y), m(size.Z))
	part.CFrame = CFrame.new(m(centre.X), m(centre.Y), m(centre.Z))
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function ObstacleTrackBuilder.build(track: Folder, pads: Folder)
	local face = ObstacleTrackBuilder.FACE_Z_M
	for _, lane in ObstacleTrackBuilder.LANES do
		if lane.height > 0 then
			block(
				track,
				lane.name,
				Vector3.new(lane.width, lane.height, lane.depth),
				Vector3.new(lane.x, lane.height * 0.5, face - lane.depth * 0.5),
				Color3.fromRGB(230, 170, 40)
			)
		end
		local pad = block(
			pads,
			lane.name .. "Pad",
			Vector3.new(4, 0.08, 6),
			Vector3.new(lane.x, 0.06, ObstacleTrackBuilder.PAD_Z_M),
			Color3.fromRGB(45, 175, 255)
		)
		pad.Material = Enum.Material.Neon
		pad.CanCollide = false
		pad.Transparency = 0.7
	end
end

return table.freeze(ObstacleTrackBuilder)
