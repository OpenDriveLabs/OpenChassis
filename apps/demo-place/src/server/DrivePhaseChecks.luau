--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)

local AudioRig = require(ReplicatedStorage.OpenChassis.Core.Client.AudioRig)
local InputActionRig = require(ReplicatedStorage.OpenChassis.Core.Client.InputActionRig)

export type ScenarioResult = {
	name: string,
	passed: boolean,
	details: string,
	metrics: { [string]: any }?,
}

local function fail(name: string, details: string): ScenarioResult
	return { name = name, passed = false, details = details }
end

local function pass(name: string, details: string): ScenarioResult
	return { name = name, passed = true, details = details }
end

local function runPhase4SimcadeCheck(): ScenarioResult
	local defaultTune = OpenChassisCore.Tunes.get("Default")
	if defaultTune == nil then
		return fail("Phase4SimcadeCheck", "Missing Default tune")
	end

	local sim = defaultTune.Simcade
	if
		sim.pacejkaTire.pacejkaD <= 0
		or sim.pacejkaTire.wheelInertiaKgm2 <= 0
		or sim.arbCamber.frontArbStiffnessNm <= 0
		or sim.forcedInduction.maxBoostBar <= 0
	then
		return fail("Phase4SimcadeCheck", "Invalid Simcade tune fields")
	end

	local dryGrip = Physics.SurfaceMap.resolve("Asphalt", 0, sim.tireCompound)
	local iceGrip = Physics.SurfaceMap.resolve("Ice", 0.5, sim.tireCompound)
	if dryGrip.gripScale <= iceGrip.gripScale then
		return fail("Phase4SimcadeCheck", "SurfaceMap Dry Asphalt must exceed Ice grip")
	end

	local clientFolder = ReplicatedStorage.OpenChassis.Core:FindFirstChild("Client")
	if clientFolder == nil or clientFolder:FindFirstChild("CornerTractionStep") == nil then
		return fail("Phase4SimcadeCheck", "Missing Core.Client.CornerTractionStep")
	end

	local vehicles = Workspace:FindFirstChild("Vehicles")
	local demoCar = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	local hull = if demoCar ~= nil then demoCar:FindFirstChild("#CollisionHull", true) else nil
	if hull == nil or not hull:IsA("BasePart") or not hull.CanCollide then
		return fail("Phase4SimcadeCheck", "Missing collidable #CollisionHull on DemoCar")
	end

	return pass(
		"Phase4SimcadeCheck",
		string.format(
			"Pacejka/ARB/Turbo/Assists + #CollisionHull active (compound=%s, dry=%.2f, ice=%.2f)",
			sim.tireCompound,
			dryGrip.gripScale,
			iceGrip.gripScale
		)
	)
end

local function runPhase5MultiplayerCheck(): ScenarioResult
	local remotes = ReplicatedStorage.OpenChassis:FindFirstChild("Remotes")
	local remote = if remotes ~= nil then remotes:FindFirstChild("VehicleSnapshot") else nil
	if remote == nil or not remote:IsA("UnreliableRemoteEvent") then
		return fail("Phase5MultiplayerCheck", "Missing UnreliableRemoteEvent VehicleSnapshot")
	end

	local clientFolder = ReplicatedStorage.OpenChassis.Core:FindFirstChild("Client")
	if clientFolder == nil or clientFolder:FindFirstChild("RemoteReplicator") == nil then
		return fail("Phase5MultiplayerCheck", "Missing Core.Client.RemoteReplicator")
	end

	local vehicles = Workspace:FindFirstChild("Vehicles")
	local demoCar = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if demoCar == nil or not demoCar:IsA("Model") then
		return fail("Phase5MultiplayerCheck", "Missing Workspace.Vehicles.DemoCar")
	end

	local netId = demoCar:GetAttribute("OpenChassisNetId")
	if typeof(netId) ~= "number" or netId < 1 then
		return fail("Phase5MultiplayerCheck", "DemoCar missing valid OpenChassisNetId")
	end

	local codec = OpenChassisCore.SnapshotCodec
	local snapBufMod = OpenChassisCore.SnapshotBuffer
	local buf = buffer.create(codec.PACKET_SIZE)
	local tx = codec.createSnapshot()
	local rx = codec.createSnapshot()
	tx.netId = netId
	tx.serverTime = 12.5
	tx.px, tx.py, tx.pz = 10.5, 2.25, -44.0
	tx.steerRad = 0.22
	tx.wheelOmegaRadSec = 38.4
	tx.travel0 = 0.65
	codec.encodeInto(buf, 0, tx)
	if not codec.decodeInto(buf, 0, rx) or math.abs(rx.px - 10.5) > 0.01 then
		return fail("Phase5MultiplayerCheck", "SnapshotCodec buffer round-trip mismatch")
	end

	local pb = snapBufMod.create(0.10)
	snapBufMod.push(pb, rx)
	rx.serverTime = 12.55
	rx.px = 12.5
	snapBufMod.push(pb, rx)
	local sampled = codec.createSnapshot()
	if not snapBufMod.sampleInto(pb, 12.625, sampled) or math.abs(sampled.px - 11.5) > 0.05 then
		return fail("Phase5MultiplayerCheck", "SnapshotBuffer 100 ms interpolation failed")
	end

	OpenChassisCore.Server.setCollisionMode(demoCar, "None")
	local modeOff = demoCar:GetAttribute("CollisionMode")
	OpenChassisCore.Server.setCollisionMode(demoCar, "KinematicSolid")
	local modeOn = demoCar:GetAttribute("CollisionMode")
	if modeOff ~= "None" or modeOn ~= "KinematicSolid" then
		return fail("Phase5MultiplayerCheck", "CollisionMode toggle failed")
	end

	return pass(
		"Phase5MultiplayerCheck",
		string.format(
			"netId=%d packet=%dB rate=%.2fKbps interpPx=%.2f CollisionMode=KinematicSolid",
			netId,
			codec.PACKET_SIZE,
			codec.BANDWIDTH_KBPS,
			sampled.px
		)
	)
end

local function runPhase6SdkCheck(): ScenarioResult
	local defaultTune = OpenChassisCore.Tunes.get("Default")
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local demoCar = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if defaultTune == nil or demoCar == nil or not demoCar:IsA("Model") then
		return fail("Phase6SdkCheck", "Missing Default tune or DemoCar")
	end

	for _, desc in demoCar:GetDescendants() do
		if desc:IsA("Sound") then
			return fail("Phase6SdkCheck", "Found legacy Sound inside DemoCar: " .. desc.Name)
		end
	end

	local sdk = OpenChassisCore.SDK
	local badOk = sdk.registerPlugin({
		id = "phase6.bad-version",
		minCoreVersion = "99.0.0",
		mount = function() end,
	})
	if badOk then
		return fail("Phase6SdkCheck", "SDK failed to reject incompatible minCoreVersion")
	end

	local inputRig = InputActionRig.create(defaultTune, Workspace)
	local iasOk = inputRig.getContext():IsA("InputContext")
		and inputRig.getAction("Throttle") ~= nil
		and inputRig.getAction("Steer") ~= nil
		and inputRig.rebind("PBrake", Enum.KeyCode.Space)

	local tempPart = Instance.new("Part")
	tempPart.Anchored = true
	tempPart.Parent = Workspace
	local audioRig = AudioRig.create(tempPart)

	sdk.clearPlugins()
	local regEngineOk = sdk.registerPlugin(sdk.OfficialPlugins.EngineAudioPlugin)
	local regNosOk = sdk.registerPlugin(sdk.OfficialPlugins.NitrousBoostPlugin)
	local host = sdk.PluginHost.create({
		vehicleId = "DemoCar",
		tuneId = "Default",
		model = demoCar,
		telemetry = {
			speedMs = 20,
			engineRpm = 4500,
			gear = 3,
			throttle = 0.8,
			brake = 0,
			steerAngleRad = 0,
			absActive = false,
			tcsActive = false,
			escActive = false,
		},
		inputRig = inputRig,
		audioRig = audioRig,
	})

	local hasPlayer = tempPart:FindFirstChild("EnginePlayer", true) ~= nil
	local hasWire = tempPart:FindFirstChildOfClass("Folder") ~= nil
		and audioRig.getEmitter():IsA("AudioEmitter")
	local hookCount = host.getHookCount()
	local actionOk = inputRig.getAction("NitrousBoost") ~= nil

	host.destroy()
	audioRig.destroy()
	inputRig.destroy()
	tempPart:Destroy()
	sdk.clearPlugins()

	if
		not (
			iasOk
			and regEngineOk
			and regNosOk
			and hasPlayer
			and hasWire
			and hookCount == 2
			and actionOk
		)
	then
		return fail(
			"Phase6SdkCheck",
			string.format(
				"ias=%s plugins=%s/%s player=%s wire=%s hooks=%d action=%s",
				tostring(iasOk),
				tostring(regEngineOk),
				tostring(regNosOk),
				tostring(hasPlayer),
				tostring(hasWire),
				hookCount,
				tostring(actionOk)
			)
		)
	end

	return pass(
		"Phase6SdkCheck",
		string.format(
			"IAS InputContext+rebind OK; AudioEmitter+AudioPlayer+Wire OK; %d official plugins mounted",
			hookCount
		)
	)
end

return table.freeze({
	Phase4SimcadeCheck = runPhase4SimcadeCheck,
	Phase5MultiplayerCheck = runPhase5MultiplayerCheck,
	Phase6SdkCheck = runPhase6SdkCheck,
})
