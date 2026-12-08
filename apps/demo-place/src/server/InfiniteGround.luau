--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local TILE_SIZE_METERS = 400
local TILE_THICKNESS_METERS = 2
local GRID_RADIUS = 1

local InfiniteGround = {}
local heartbeatConn: RBXScriptConnection? = nil
local tiles: { { part: Part, gx: number, gz: number } } = {}
local currentCenterGx = 0
local currentCenterGz = 0

local function m(meters: number): number
	return Units.metersToStuds(meters)
end

local function removeDefaultBaseplate()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil then
		baseplate:Destroy()
	end
end

local function getFocusPosition(): Vector3?
	local vehicles = Workspace:FindFirstChild("Vehicles")
	if vehicles ~= nil then
		local demoCar = vehicles:FindFirstChild("DemoCar")
		if demoCar ~= nil and demoCar:IsA("Model") then
			local seat = demoCar:FindFirstChild("DriveSeat")
			if seat ~= nil and seat:IsA("BasePart") then
				return seat.Position
			end
			return demoCar:GetPivot().Position
		end
	end
	return nil
end

local function updateGridCenter(gx: number, gz: number)
	currentCenterGx = gx
	currentCenterGz = gz
	local tileSizeStuds = m(TILE_SIZE_METERS)
	local centerYStuds = m(-TILE_THICKNESS_METERS * 0.5)
	for _, entry in tiles do
		local worldX = (gx + entry.gx) * tileSizeStuds
		local worldZ = (gz + entry.gz) * tileSizeStuds
		entry.part.Position = Vector3.new(worldX, centerYStuds, worldZ)
	end
end

function InfiniteGround.ensureBuilt(track: Folder): Folder
	removeDefaultBaseplate()

	local existing = track:FindFirstChild("InfiniteGround")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end

	table.clear(tiles)
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end

	local folder = Instance.new("Folder")
	folder.Name = "InfiniteGround"

	local tileSizeStuds = m(TILE_SIZE_METERS)
	local thicknessStuds = m(TILE_THICKNESS_METERS)
	local centerYStuds = m(-TILE_THICKNESS_METERS * 0.5)

	for dx = -GRID_RADIUS, GRID_RADIUS do
		for dz = -GRID_RADIUS, GRID_RADIUS do
			local tile = Instance.new("Part")
			tile.Name = string.format("Tile_%d_%d", dx, dz)
			tile.Anchored = true
			tile.CanCollide = true
			tile.Material = Enum.Material.Asphalt
			tile.Color = Color3.fromRGB(40, 42, 46)
			tile.Size = Vector3.new(tileSizeStuds, thicknessStuds, tileSizeStuds)
			tile.Position = Vector3.new(dx * tileSizeStuds, centerYStuds, dz * tileSizeStuds)
			tile.TopSurface = Enum.SurfaceType.Smooth
			tile.BottomSurface = Enum.SurfaceType.Smooth
			tile:SetAttribute("Wetness", 0)
			tile.Parent = folder
			table.insert(tiles, { part = tile, gx = dx, gz = dz })
		end
	end

	folder.Parent = track
	currentCenterGx = 0
	currentCenterGz = 0

	heartbeatConn = RunService.Heartbeat:Connect(function()
		local pos = getFocusPosition()
		if pos == nil then
			return
		end
		local gx = math.round(pos.X / tileSizeStuds)
		local gz = math.round(pos.Z / tileSizeStuds)
		if gx ~= currentCenterGx or gz ~= currentCenterGz then
			updateGridCenter(gx, gz)
		end
	end)

	return folder
end

return table.freeze(InfiniteGround)
