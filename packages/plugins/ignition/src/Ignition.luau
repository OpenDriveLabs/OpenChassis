--!strict

local IgnitionLogic = require("./IgnitionLogic")

type IgnitionPhase = IgnitionLogic.IgnitionPhase
type IgnitionState = IgnitionLogic.IgnitionState
type IgnitionInput = IgnitionLogic.IgnitionInput

type TelemetryLike = {
	engineRpm: number,
}

type PhysicsModifiersLike = {
	torqueMultiplier: number,
}

type NetworkApiLike = {
	send: (channel: string, payload: unknown) -> (),
	onReceive: (channel: string, handler: (payload: unknown) -> ()) -> RBXScriptConnection,
}

type CleanupLike = {
	add: (self: CleanupLike, taskItem: (() -> ()) | RBXScriptConnection) -> (),
	clean: (self: CleanupLike) -> (),
}

-- Structural subset of the core `PluginContext`; the real context satisfies it.
type IgnitionContext = {
	vehicleId: string,
	input: {
		addAction: (
			name: string,
			actionType: Enum.InputActionType,
			keyCode: Enum.KeyCode?
		) -> InputAction,
		rebind: (actionName: string, keyCode: Enum.KeyCode) -> boolean,
		getState: (actionName: string) -> any,
	},
	network: NetworkApiLike?,
	hooks: {
		onPhysicsStep: (fn: (telemetry: any, dt: number, out: any) -> ()) -> () -> (),
	},
	cleanup: CleanupLike,
}

type RegisteredPlugin = {
	id: string,
	owner: Instance?,
	dispose: (() -> ())?,
}

type SdkLike = {
	registerPlugin: (plugin: any) -> (boolean, string?),
	unregisterPlugin: (pluginId: string) -> boolean,
	getPlugins: () -> { RegisteredPlugin },
}

local PLUGIN_ID = "openchassis.ignition"
local MIN_CORE_VERSION = "0.8.0"
local ACTION_TOGGLE = "IgnitionToggle"
local ACTION_ACCESSORY = "IgnitionAccessory"
local DEFAULT_TOGGLE_KEY = Enum.KeyCode.F
local DEFAULT_ACCESSORY_KEY = Enum.KeyCode.G
local STATE_CHANNEL = "ignition.state"
local COMMAND_CHANNEL = "ignition.command"

local mounted: { [CleanupLike]: boolean } = {}
local installedSdk: SdkLike? = nil
local uninstalling = false
local ownPlugin: any = nil -- assigned below; uninstall needs it before the table exists

local Ignition = {}

local function findRegistered(sdk: SdkLike, plugin: any): RegisteredPlugin?
	for _, registered in sdk.getPlugins() do
		if (registered :: any) == plugin then
			return registered
		end
	end
	return nil
end

--- Unregisters this copy (only if it is the one registered) and cleans up every mounted
--- ignition session, including its physics hooks and input listeners.
local function uninstall()
	local sdk = installedSdk
	installedSdk = nil
	if sdk ~= nil and findRegistered(sdk, ownPlugin) ~= nil then
		sdk.unregisterPlugin(PLUGIN_ID)
	end
	local live: { CleanupLike } = {}
	for cleanup in mounted do
		table.insert(live, cleanup)
	end
	for _, cleanup in live do
		cleanup:clean()
	end
end

local function removedFromDataModel(): boolean
	return not script:IsDescendantOf(game)
end

local function scheduleUninstall()
	if uninstalling then
		return
	end
	uninstalling = true
	task.defer(uninstall)
end

local function publishState(
	network: NetworkApiLike?,
	vehicleId: string,
	state: IgnitionState,
	previousPhase: IgnitionPhase?
)
	if network == nil then
		return
	end
	network.send(STATE_CHANNEL, {
		vehicleId = vehicleId,
		phase = state.phase,
		previousPhase = previousPhase,
		torqueMultiplier = state.torqueMultiplier,
		battery = state.battery,
		cooldownRemainingSec = state.cooldownRemainingSec,
		lastFault = state.lastFault,
	})
end

Ignition.ID = PLUGIN_ID
Ignition.MIN_CORE_VERSION = MIN_CORE_VERSION
Ignition.ACTION_TOGGLE = ACTION_TOGGLE
Ignition.ACTION_ACCESSORY = ACTION_ACCESSORY
Ignition.DEFAULT_TOGGLE_KEY = DEFAULT_TOGGLE_KEY
Ignition.DEFAULT_ACCESSORY_KEY = DEFAULT_ACCESSORY_KEY
Ignition.STATE_CHANNEL = STATE_CHANNEL
Ignition.COMMAND_CHANNEL = COMMAND_CHANNEL
Ignition.uninstall = uninstall

ownPlugin = table.freeze({
	id = PLUGIN_ID,
	minCoreVersion = MIN_CORE_VERSION,
	owner = script :: Instance,
	dispose = uninstall,
	mount = function(ctx: IgnitionContext)
		if removedFromDataModel() then
			scheduleUninstall()
			return
		end

		local cleanup = ctx.cleanup
		mounted[cleanup] = true
		cleanup:add(function()
			mounted[cleanup] = nil
		end)

		local toggleAction =
			ctx.input.addAction(ACTION_TOGGLE, Enum.InputActionType.Bool, DEFAULT_TOGGLE_KEY)
		local accessoryAction =
			ctx.input.addAction(ACTION_ACCESSORY, Enum.InputActionType.Bool, DEFAULT_ACCESSORY_KEY)

		local state = IgnitionLogic.createState("Off")
		local stepInput: IgnitionInput = {
			crankHeld = false,
			togglePressed = false,
			accessoryPressed = false,
			engineRpm = nil,
			forceStall = false,
		}

		local toggleQueued = false
		local accessoryQueued = false
		local stallQueued = false
		local requireReleaseBeforeCrank = false

		cleanup:add(toggleAction.Pressed:Connect(function()
			if state.phase == "Running" then
				toggleQueued = true
			end
		end))
		cleanup:add(toggleAction.Released:Connect(function()
			requireReleaseBeforeCrank = false
		end))
		cleanup:add(accessoryAction.Pressed:Connect(function()
			accessoryQueued = true
		end))

		local network = ctx.network
		if network ~= nil then
			network.onReceive(COMMAND_CHANNEL, function(payload: unknown)
				if typeof(payload) ~= "table" then
					return
				end
				local cmd = (payload :: { command: unknown }).command
				if cmd == "toggle" then
					toggleQueued = true
				elseif cmd == "accessory" then
					accessoryQueued = true
				elseif cmd == "stall" then
					stallQueued = true
				end
			end)
			publishState(network, ctx.vehicleId, state, nil)
		end

		ctx.hooks.onPhysicsStep(
			function(telemetry: TelemetryLike, dt: number, out: PhysicsModifiersLike)
				if removedFromDataModel() then
					scheduleUninstall()
					return
				end

				local rawToggleHeld = toggleAction:GetState() == true
				if requireReleaseBeforeCrank and not rawToggleHeld then
					requireReleaseBeforeCrank = false
				end

				local prevPhase: IgnitionPhase = state.phase
				if prevPhase == "Running" then
					stepInput.crankHeld = false
					stepInput.togglePressed = toggleQueued
				else
					stepInput.crankHeld = rawToggleHeld and not requireReleaseBeforeCrank
					stepInput.togglePressed = toggleQueued and not stepInput.crankHeld
				end
				stepInput.accessoryPressed = accessoryQueued
				stepInput.engineRpm = telemetry.engineRpm
				stepInput.forceStall = stallQueued

				toggleQueued = false
				accessoryQueued = false
				stallQueued = false

				IgnitionLogic.step(state, stepInput, dt)
				if prevPhase == "Running" and state.phase == "Off" and rawToggleHeld then
					requireReleaseBeforeCrank = true
				end

				out.torqueMultiplier *= state.torqueMultiplier
				if state.phase ~= prevPhase then
					publishState(network, ctx.vehicleId, state, prevPhase)
				end
			end
		)
	end,
})

Ignition.plugin = ownPlugin

local function isCompatible(sdk: any): boolean
	return typeof(sdk) == "table"
		and typeof(sdk.registerPlugin) == "function"
		and typeof(sdk.unregisterPlugin) == "function"
		and typeof(sdk.getPlugins) == "function"
end

--- Registers the plugin. A registration left by a removed copy of this same package (for example
--- the previous `StarterGui` clone after a respawn) is replaced; a live duplicate is rejected.
function Ignition.install(sdk: any): (boolean, string?)
	if not isCompatible(sdk) then
		return false,
			`this OpenChassis core has no plugin registration API (requires >= {MIN_CORE_VERSION})`
	end
	local api = sdk :: SdkLike

	local ok, err = api.registerPlugin(ownPlugin)
	if not ok then
		for _, registered in api.getPlugins() do
			local owner = registered.owner
			local dispose = registered.dispose
			if registered.id == PLUGIN_ID and owner ~= nil and dispose ~= nil then
				if not owner:IsDescendantOf(game) then
					dispose()
					ok, err = api.registerPlugin(ownPlugin)
				end
				break
			end
		end
	end
	if ok then
		installedSdk = api
		uninstalling = false
	end
	return ok, err
end

return table.freeze(Ignition)
