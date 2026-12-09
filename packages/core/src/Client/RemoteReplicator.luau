--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Profiler = require("../Shared/Profiler")
local RemoteWheelRig = require("./RemoteWheelRig")
local SnapshotBuffer = require("../Shared/SnapshotBuffer")
local SnapshotCodec = require("../Shared/SnapshotCodec")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type ResolvedRig = VehicleRig.ResolvedRig
type VehicleTune = TuneTypes.VehicleTune
type RemoteWheel = RemoteWheelRig.RemoteWheel

type RemoteVehicleEntry = {
	model: Model,
	driveSeat: VehicleSeat,
	weightBrick: BasePart,
	hull: BasePart?,
	tune: VehicleTune,
	wheels: { RemoteWheel },
	playback: SnapshotBuffer.PlaybackBuffer,
	netId: number,
	lastRxClock: number,
	active: boolean,
	netIdConn: RBXScriptConnection,
}

local SNAPSHOT_TIMEOUT_SEC = 0.75

local RemoteReplicator = {}
local running = false
local localModel: Model? = nil
local remoteConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil
local entriesByModel: { [Model]: RemoteVehicleEntry } = {}
local entriesByNetId: { [number]: RemoteVehicleEntry } = {}
local scratchRx = SnapshotCodec.createSnapshot()
local scratchSample = SnapshotCodec.createSnapshot()
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}

local function resolveRemote(): UnreliableRemoteEvent?
	local root = ReplicatedStorage:FindFirstChild("OpenChassis")
	local remotes = if root ~= nil then root:FindFirstChild("Remotes") else nil
	local ev = if remotes ~= nil then remotes:FindFirstChild("VehicleSnapshot") else nil
	return if ev ~= nil and ev:IsA("UnreliableRemoteEvent") then ev else nil
end

local function syncNetId(entry: RemoteVehicleEntry)
	if entry.netId > 0 and entriesByNetId[entry.netId] == entry then
		entriesByNetId[entry.netId] = nil
	end
	local attr = entry.model:GetAttribute("OpenChassisNetId")
	local newId = if typeof(attr) == "number" then math.floor(attr) else 0
	entry.netId = newId
	if newId > 0 then
		entriesByNetId[newId] = entry
	end
end

local function applyCollisionMode(entry: RemoteVehicleEntry)
	local hull = entry.hull
	if hull == nil then
		return
	end
	local mode = entry.model:GetAttribute("CollisionMode")
	hull.CanCollide = mode ~= "None"
end

local function onPreRender(dtRender: number)
	if not running then
		return
	end
	Profiler.beginScope("RemoteVehicleStep")
	local nowServer = Workspace:GetServerTimeNow()
	local nowClock = os.clock()
	local safeDt = math.clamp(dtRender, 0, 0.1)
	table.clear(moveParts)
	table.clear(moveCFrames)

	for model, entry in entriesByModel do
		if model == localModel then
			entry.active = false
			continue
		end
		if entry.weightBrick.Parent == nil then
			continue
		end
		if #entry.wheels == 0 then
			local resolved = VehicleRig.resolve(model)
			if resolved ~= nil then
				entry.wheels = RemoteWheelRig.build(resolved, entry.tune)
			end
		end
		if entry.hull == nil then
			local h = model:FindFirstChild("#CollisionHull", true)
			if h ~= nil and h:IsA("BasePart") then
				entry.hull = h
			end
		end
		if
			nowClock - entry.lastRxClock <= SNAPSHOT_TIMEOUT_SEC
			and SnapshotBuffer.sampleInto(entry.playback, nowServer, scratchSample)
		then
			entry.active = true
			applyCollisionMode(entry)
			table.insert(moveParts, entry.weightBrick)
			table.insert(
				moveCFrames,
				CFrame.new(
					scratchSample.px,
					scratchSample.py,
					scratchSample.pz,
					scratchSample.qx,
					scratchSample.qy,
					scratchSample.qz,
					scratchSample.qw
				)
			)
			RemoteWheelRig.update(entry.wheels, scratchSample, safeDt)
		else
			entry.active = false
		end
	end

	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	Profiler.endScope("RemoteVehicleStep")
end

function RemoteReplicator.injectSnapshot(payload: buffer): boolean
	if not SnapshotCodec.decodeInto(payload, 0, scratchRx) then
		return false
	end
	local entry = entriesByNetId[scratchRx.netId]
	if entry == nil or entry.model == localModel then
		return false
	end
	if SnapshotBuffer.push(entry.playback, scratchRx) then
		entry.lastRxClock = os.clock()
		return true
	end
	return false
end

function RemoteReplicator.registerVehicle(rig: ResolvedRig, tune: VehicleTune)
	local model = rig.model
	if entriesByModel[model] ~= nil then
		return
	end
	local weightInst = rig.body:FindFirstChild("#Weight")
	local weightBrick: BasePart = if weightInst ~= nil and weightInst:IsA("BasePart")
		then weightInst
		else rig.driveSeat
	local hullInst = model:FindFirstChild("#CollisionHull", true)
	local hull: BasePart? = if hullInst ~= nil and hullInst:IsA("BasePart") then hullInst else nil

	local entry: RemoteVehicleEntry = {
		model = model,
		driveSeat = rig.driveSeat,
		weightBrick = weightBrick,
		hull = hull,
		tune = tune,
		wheels = RemoteWheelRig.build(rig, tune),
		playback = SnapshotBuffer.create(),
		netId = 0,
		lastRxClock = 0,
		active = false,
		netIdConn = model:GetAttributeChangedSignal("OpenChassisNetId"):Connect(function()
			local current = entriesByModel[model]
			if current ~= nil then
				syncNetId(current)
			end
		end),
	}
	entriesByModel[model] = entry
	syncNetId(entry)
end

function RemoteReplicator.unregisterVehicle(model: Model)
	local entry = entriesByModel[model]
	if entry == nil then
		return
	end
	entry.netIdConn:Disconnect()
	if entry.netId > 0 and entriesByNetId[entry.netId] == entry then
		entriesByNetId[entry.netId] = nil
	end
	entriesByModel[model] = nil
end

function RemoteReplicator.setLocalModel(model: Model?)
	localModel = model
	if model ~= nil and entriesByModel[model] ~= nil then
		SnapshotBuffer.clear(entriesByModel[model].playback)
	end
end

local function tryBindRemote()
	if remoteConn ~= nil or not running then
		return
	end
	local ev = resolveRemote()
	if ev ~= nil then
		remoteConn = ev.OnClientEvent:Connect(function(payload: unknown)
			if typeof(payload) == "buffer" then
				RemoteReplicator.injectSnapshot(payload :: buffer)
			end
		end)
	end
end

function RemoteReplicator.start()
	if running then
		return
	end
	running = true
	tryBindRemote()
	renderConn = RunService.PreRender:Connect(function(dtRender: number)
		if remoteConn == nil then
			tryBindRemote()
		end
		onPreRender(dtRender)
	end)
end

function RemoteReplicator.stop()
	if not running then
		return
	end
	running = false
	if remoteConn ~= nil then
		remoteConn:Disconnect()
		remoteConn = nil
	end
	if renderConn ~= nil then
		renderConn:Disconnect()
		renderConn = nil
	end
	for model, _ in entriesByModel do
		RemoteReplicator.unregisterVehicle(model)
	end
	table.clear(moveParts)
	table.clear(moveCFrames)
end

return table.freeze(RemoteReplicator)
