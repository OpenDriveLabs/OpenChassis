--!strict

local Players = game:GetService("Players")

local DriveSession = require("@self/DriveSession")
local DriveTypes = require("@self/DriveTypes")
local NextGenCornerStep = require("@self/NextGenCornerStep")
local NextGenVisualBridge = require("@self/NextGenVisualBridge")
local RemoteReplicator = require("@self/RemoteReplicator")
local TireDeformRig = require("@self/TireDeformRig")
local TireVfxRig = require("@self/TireVfxRig")
local Types = require("./Shared/Types")
local VehicleRegistry = require("./Shared/VehicleRegistry")

export type NextGenState = NextGenCornerStep.NextGenState
export type NextGenCornerState = NextGenCornerStep.NextGenCornerState
export type NextGenBridgeHandle = NextGenVisualBridge.BridgeHandle
export type NextGenBridgeConfig = NextGenVisualBridge.BridgeConfig
export type TireDeformRigHandle = TireDeformRig.RigHandle
export type TireDeformDriver = TireDeformRig.DeformDriver
export type TireVfxRigHandle = TireVfxRig.RigHandle
export type TireVfxDriver = TireVfxRig.FeedbackDriver

type TelemetrySnapshot = Types.TelemetrySnapshot
type RegisteredVehicle = VehicleRegistry.RegisteredVehicle
type VirtualInput = DriveTypes.VirtualInput

local Client = {}
local running = false
local registry: VehicleRegistry.RegistryHandle? = nil
local activeSession: DriveSession.SessionHandle? = nil
local activeModel: Model? = nil
local pendingVirtualInput: VirtualInput? = nil
local seatConnections: { [Model]: RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}
local seatWatcherToken = 0

local function destroyActiveSession()
	if activeSession ~= nil then
		activeSession.destroy()
		activeSession = nil
	end
	activeModel = nil
	RemoteReplicator.setLocalModel(nil)
end

local function waitForInitialized(model: Model): boolean
	local deadline = os.clock() + 5.0
	while running and model.Parent ~= nil and os.clock() < deadline do
		if model:GetAttribute("OpenChassisInitialized") == true then
			return true
		end
		task.wait(0.05)
	end
	return running and model.Parent ~= nil and model:GetAttribute("OpenChassisInitialized") == true
end

local function finishAttachSession(vehicle: RegisteredVehicle)
	local localPlayer = Players.LocalPlayer
	local character = if localPlayer ~= nil then localPlayer.Character else nil
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil or vehicle.rig.driveSeat.Occupant ~= humanoid then
		return
	end
	activeModel = vehicle.rig.model
	RemoteReplicator.setLocalModel(activeModel)
	local session = DriveSession.create(vehicle.rig, vehicle.tune)
	if pendingVirtualInput ~= nil then
		session.setVirtualInput(pendingVirtualInput)
	end
	activeSession = session
end

local function attachSessionForVehicle(vehicle: RegisteredVehicle)
	local model = vehicle.rig.model
	if activeModel == model and activeSession ~= nil then
		return
	end

	destroyActiveSession()
	seatWatcherToken += 1
	local myToken = seatWatcherToken

	if model:GetAttribute("OpenChassisInitialized") == true then
		finishAttachSession(vehicle)
		return
	end

	task.spawn(function()
		if not waitForInitialized(model) then
			return
		end
		if not running or myToken ~= seatWatcherToken then
			return
		end
		finishAttachSession(vehicle)
	end)
end

local function isLocalHumanoid(occupant: Humanoid?): boolean
	if occupant == nil then
		return false
	end
	local localPlayer = Players.LocalPlayer
	return localPlayer ~= nil
		and localPlayer.Character ~= nil
		and occupant.Parent == localPlayer.Character
end

local function evaluateSeat(vehicle: RegisteredVehicle)
	local occupant = vehicle.rig.driveSeat.Occupant
	if isLocalHumanoid(occupant) then
		attachSessionForVehicle(vehicle)
	elseif activeModel == vehicle.rig.model then
		destroyActiveSession()
	end
end

local function bindVehicle(vehicle: RegisteredVehicle): () -> ()
	local model = vehicle.rig.model
	RemoteReplicator.registerVehicle(vehicle.rig, vehicle.tune)
	local conn = vehicle.rig.driveSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
		evaluateSeat(vehicle)
	end)
	seatConnections[model] = conn
	evaluateSeat(vehicle)

	return function()
		local connToDisconnect = seatConnections[model]
		if connToDisconnect then
			connToDisconnect:Disconnect()
			seatConnections[model] = nil
		end
		if activeModel == model then
			destroyActiveSession()
		end
		RemoteReplicator.unregisterVehicle(model)
	end
end

local function bindCharacter(character: Model)
	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)

	local humanoid = character:WaitForChild("Humanoid", 5)
	if humanoid == nil or not humanoid:IsA("Humanoid") then
		return
	end

	table.insert(
		characterConnections,
		humanoid.Seated:Connect(function(active: boolean, seatPart: BasePart?)
			if not active or seatPart == nil then
				destroyActiveSession()
				return
			end
			if registry == nil then
				return
			end
			for _, vehicle in registry.getAll() do
				if vehicle.rig.driveSeat == seatPart then
					attachSessionForVehicle(vehicle)
					return
				end
			end
		end)
	)
end

function Client.start()
	if running then
		return
	end
	running = true
	RemoteReplicator.start()

	local handle = VehicleRegistry.create()
	handle.onAdded(bindVehicle)
	handle.start()
	registry = handle

	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		if localPlayer.Character ~= nil then
			task.spawn(bindCharacter, localPlayer.Character)
		end
		table.insert(
			characterConnections,
			localPlayer.CharacterAdded:Connect(function(char)
				bindCharacter(char)
			end)
		)
		table.insert(
			characterConnections,
			localPlayer.CharacterRemoving:Connect(function()
				destroyActiveSession()
			end)
		)
	end
end

function Client.stop()
	if not running then
		return
	end
	running = false
	seatWatcherToken += 1
	destroyActiveSession()

	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)

	for model, conn in seatConnections do
		conn:Disconnect()
		seatConnections[model] = nil
	end

	if registry ~= nil then
		registry.stop()
		registry = nil
	end
	RemoteReplicator.stop()
end

function Client.isRunning(): boolean
	return running
end

function Client.isSessionActive(): boolean
	return activeSession ~= nil
end

function Client.setVirtualInput(override: VirtualInput?)
	pendingVirtualInput = override
	if activeSession ~= nil then
		activeSession.setVirtualInput(override)
	end
end

function Client.resetActiveVehicle(targetCFrame: CFrame?)
	if activeModel ~= nil then
		for _, desc in activeModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.AssemblyLinearVelocity = Vector3.zero
				desc.AssemblyAngularVelocity = Vector3.zero
			end
		end
		if targetCFrame ~= nil then
			activeModel:PivotTo(targetCFrame)
		end
	end
	if activeSession ~= nil then
		activeSession.resetState()
	end
end

function Client.getActiveTelemetry(): TelemetrySnapshot?
	if activeSession == nil then
		return nil
	end
	return activeSession.getTelemetry()
end

-- The active drive session (diagnostics such as DriveBench read its state and suspension).
function Client.getActiveSession(): DriveSession.SessionHandle?
	return activeSession
end

function Client.getRegistry(): VehicleRegistry.RegistryHandle?
	return registry
end

Client.NextGenCornerStep = NextGenCornerStep
Client.NextGenVisualBridge = NextGenVisualBridge
Client.TireDeformRig = TireDeformRig
Client.TireVfxRig = TireVfxRig

return table.freeze(Client)
