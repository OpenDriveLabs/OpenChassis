--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SnapshotCodec = require("../Shared/SnapshotCodec")
local Types = require("../Shared/Types")

type VehicleRelayEntry = {
	netId: number,
	model: Model,
	driveSeat: VehicleSeat,
	lastRxTime: number,
}

local REMOTES_FOLDER_NAME = "Remotes"
local REMOTE_NAME = "VehicleSnapshot"
local MIN_SEND_INTERVAL_SEC = 0.035
local MAX_TIME_SKEW_SEC = 2.0

local NetworkRelay = {}
local running = false
local nextNetId = 0
local remoteEvent: UnreliableRemoteEvent? = nil
local remoteConn: RBXScriptConnection? = nil
local entriesByNetId: { [number]: VehicleRelayEntry } = {}
local netIdByModel: { [Model]: number } = {}
local scratchSnap = SnapshotCodec.createSnapshot()

local function getOrCreateRemote(): UnreliableRemoteEvent
	local root = ReplicatedStorage:FindFirstChild("OpenChassis") or ReplicatedStorage
	local existingFolder = root:FindFirstChild(REMOTES_FOLDER_NAME)
	local folder: Folder
	if existingFolder ~= nil and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		local created = Instance.new("Folder")
		created.Name = REMOTES_FOLDER_NAME
		created.Parent = root
		folder = created
	end

	local existingRemote = folder:FindFirstChild(REMOTE_NAME)
	if existingRemote ~= nil and existingRemote:IsA("UnreliableRemoteEvent") then
		return existingRemote
	end
	if existingRemote ~= nil then
		existingRemote:Destroy()
	end
	local createdRemote = Instance.new("UnreliableRemoteEvent")
	createdRemote.Name = REMOTE_NAME
	createdRemote.Parent = folder
	return createdRemote
end

local function isDriverAuthorized(player: Player, entry: VehicleRelayEntry): boolean
	local occupant = entry.driveSeat.Occupant
	local character = player.Character
	if occupant == nil or character == nil then
		return false
	end
	return occupant.Parent == character
end

local function onServerSnapshot(player: Player, payload: unknown)
	if typeof(payload) ~= "buffer" then
		return
	end
	local buf = payload :: buffer
	if buffer.len(buf) ~= SnapshotCodec.PACKET_SIZE then
		return
	end
	if not SnapshotCodec.decodeInto(buf, 0, scratchSnap) then
		return
	end

	local entry = entriesByNetId[scratchSnap.netId]
	if entry == nil or entry.model.Parent == nil then
		return
	end
	if not isDriverAuthorized(player, entry) then
		return
	end

	local now = Workspace:GetServerTimeNow()
	if now - entry.lastRxTime < MIN_SEND_INTERVAL_SEC then
		return
	end
	entry.lastRxTime = now

	local outPayload = buf
	if math.abs(scratchSnap.serverTime - now) > MAX_TIME_SKEW_SEC then
		scratchSnap.serverTime = now
		outPayload = buffer.create(SnapshotCodec.PACKET_SIZE)
		SnapshotCodec.encodeInto(outPayload, 0, scratchSnap)
	end

	local remote = remoteEvent
	if remote == nil then
		return
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			remote:FireClient(other, outPayload)
		end
	end
end

function NetworkRelay.start()
	if running then
		return
	end
	running = true
	local remote = getOrCreateRemote()
	remoteEvent = remote
	remoteConn = remote.OnServerEvent:Connect(onServerSnapshot)
end

function NetworkRelay.stop()
	if not running then
		return
	end
	running = false
	if remoteConn ~= nil then
		remoteConn:Disconnect()
		remoteConn = nil
	end
	table.clear(entriesByNetId)
	table.clear(netIdByModel)
end

function NetworkRelay.registerVehicle(model: Model, driveSeat: VehicleSeat): number
	local existing = netIdByModel[model]
	if existing ~= nil then
		return existing
	end
	nextNetId = (nextNetId % 65535) + 1
	while entriesByNetId[nextNetId] ~= nil do
		nextNetId = (nextNetId % 65535) + 1
	end
	local netId = nextNetId
	entriesByNetId[netId] = {
		netId = netId,
		model = model,
		driveSeat = driveSeat,
		lastRxTime = 0,
	}
	netIdByModel[model] = netId
	model:SetAttribute("OpenChassisNetId", netId)
	if model:GetAttribute("CollisionMode") == nil then
		model:SetAttribute("CollisionMode", "KinematicSolid")
	end
	return netId
end

function NetworkRelay.unregisterVehicle(model: Model)
	local netId = netIdByModel[model]
	if netId ~= nil then
		entriesByNetId[netId] = nil
		netIdByModel[model] = nil
	end
end

function NetworkRelay.setCollisionMode(model: Model, mode: Types.CollisionMode)
	model:SetAttribute("CollisionMode", mode)
end

function NetworkRelay.getRemote(): UnreliableRemoteEvent?
	return remoteEvent
end

return table.freeze(NetworkRelay)
