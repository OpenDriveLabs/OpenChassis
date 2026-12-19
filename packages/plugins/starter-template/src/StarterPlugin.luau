--!strict

--- Official OpenChassis starter plugin template (pit-lane / cruise speed limiter).
--- Demonstrates every core PluginContext surface (`input`, `telemetry`, `hooks`, `cleanup`)
--- alongside a pure-Luau helper (`computeSpeedLimiterScale`) testable headlessly in Lune.

type TelemetryLike = {
	speedMs: number,
	engineRpm: number,
	gear: number,
	throttle: number,
	brake: number,
}

type PhysicsModifiersLike = {
	torqueMultiplier: number,
	brakeBiasOffset: number,
	rideHeightOffsetMeters: number,
	extraForceWorld: vector?,
}

type NetworkApiLike = {
	send: (channel: string, payload: unknown) -> (),
	onReceive: (channel: string, handler: (payload: unknown) -> ()) -> RBXScriptConnection,
}

type CleanupLike = {
	add: (self: CleanupLike, taskItem: (() -> ()) | RBXScriptConnection) -> (),
	clean: (self: CleanupLike) -> (),
}

-- Structural subset of OpenChassis Core's `PluginContext`; the live context satisfies it
-- without requiring a static path to `ReplicatedStorage.OpenChassis.Core`.
type StarterContext = {
	vehicleId: string,
	tuneId: string,
	telemetry: TelemetryLike,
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

-- Customize these identifiers when forking this template into your own plugin.
local PLUGIN_ID = "example.speed-limiter"
local MIN_CORE_VERSION = "0.9.0"
local ACTION_TOGGLE = "StarterSpeedLimiterToggle"
local STATE_CHANNEL = "example.speed-limiter.state"

local DEFAULT_LIMIT_SPEED_MS = 22.22 -- ~80 km/h
local DEFAULT_FADE_BAND_MS = 3.0 -- smooth taper band above the limit (m/s)
local DEFAULT_MIN_SCALE = 0.15 -- stays within Core's [0.1, 2.0] torque clamp
local MIN_SAFE_TORQUE_SCALE = 0.1

local mounted: { [CleanupLike]: boolean } = {}
local installedSdk: SdkLike? = nil
local uninstalling = false
local ownPlugin: any = nil -- assigned below; uninstall references it before creation

local StarterPlugin = {}

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

--- Computes a torque multiplier in `[0.1, 1]` that smoothly tapers drive torque once
--- `|speedMs|` exceeds `limitSpeedMs` across `fadeBandMs`. Pure Luau (runs in Lune).
function StarterPlugin.computeSpeedLimiterScale(
	speedMs: number,
	limitSpeedMs: number,
	fadeBandMs: number?,
	minScale: number?
): number
	if not isFinite(speedMs) or not isFinite(limitSpeedMs) or limitSpeedMs <= 0 then
		return 1
	end

	local resolvedMin = if minScale ~= nil and isFinite(minScale)
		then minScale
		else DEFAULT_MIN_SCALE
	local floorScale = math.clamp(resolvedMin, MIN_SAFE_TORQUE_SCALE, 1)

	local absSpeed = math.abs(speedMs)
	if absSpeed <= limitSpeedMs then
		return 1
	end

	local resolvedBand = if fadeBandMs ~= nil and isFinite(fadeBandMs)
		then fadeBandMs
		else DEFAULT_FADE_BAND_MS
	if resolvedBand <= 0 then
		return floorScale
	end

	local overRatio = math.clamp((absSpeed - limitSpeedMs) / resolvedBand, 0, 1)
	return 1 - (1 - floorScale) * overRatio
end

local function findRegistered(sdk: SdkLike, plugin: any): RegisteredPlugin?
	for _, registered in sdk.getPlugins() do
		if (registered :: any) == plugin then
			return registered
		end
	end
	return nil
end

--- Unregisters this copy (only if it is the registered instance) and cleans up every
--- active vehicle session mounted by this plugin.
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

StarterPlugin.ID = PLUGIN_ID
StarterPlugin.MIN_CORE_VERSION = MIN_CORE_VERSION
StarterPlugin.ACTION_TOGGLE = ACTION_TOGGLE
StarterPlugin.STATE_CHANNEL = STATE_CHANNEL
StarterPlugin.DEFAULT_LIMIT_SPEED_MS = DEFAULT_LIMIT_SPEED_MS
StarterPlugin.DEFAULT_FADE_BAND_MS = DEFAULT_FADE_BAND_MS
StarterPlugin.DEFAULT_MIN_SCALE = DEFAULT_MIN_SCALE
StarterPlugin.uninstall = uninstall

ownPlugin = table.freeze({
	id = PLUGIN_ID,
	minCoreVersion = MIN_CORE_VERSION,
	owner = script :: Instance,
	dispose = uninstall,
	mount = function(ctx: StarterContext)
		if removedFromDataModel() then
			scheduleUninstall()
			return
		end

		local cleanup = ctx.cleanup
		local limiterActive = false

		-- Teardown runs in strict LIFO order: physics hook detaches first (auto-added
		-- by `onPhysicsStep`), input connection disconnects second, state resets last.
		mounted[cleanup] = true
		cleanup:add(function()
			limiterActive = false
			mounted[cleanup] = nil
		end)

		local toggleAction =
			ctx.input.addAction(ACTION_TOGGLE, Enum.InputActionType.Bool, Enum.KeyCode.L)
		cleanup:add(toggleAction.Pressed:Connect(function()
			limiterActive = not limiterActive
			-- `ctx.telemetry` is a live snapshot refreshed every step, readable outside hooks.
			local network = ctx.network
			if network ~= nil then
				network.send(STATE_CHANNEL, {
					vehicleId = ctx.vehicleId,
					active = limiterActive,
					speedMs = ctx.telemetry.speedMs,
					limitSpeedMs = DEFAULT_LIMIT_SPEED_MS,
				})
			end
		end))

		-- Hot-path hook: zero yields and zero table allocations per physics step.
		ctx.hooks.onPhysicsStep(
			function(telemetry: TelemetryLike, _dt: number, out: PhysicsModifiersLike)
				if removedFromDataModel() then
					scheduleUninstall()
					return
				end

				if not limiterActive then
					return
				end

				-- Compose multiplicatively so other plugins (Ignition, Nitrous, etc.)
				-- cooperate cleanly before Core runs `PluginRegistry.clampModifiers`.
				local scale = StarterPlugin.computeSpeedLimiterScale(
					telemetry.speedMs,
					DEFAULT_LIMIT_SPEED_MS,
					DEFAULT_FADE_BAND_MS,
					DEFAULT_MIN_SCALE
				)
				out.torqueMultiplier *= scale
			end
		)
	end,
})

StarterPlugin.plugin = ownPlugin

local function isCompatibleSdk(sdk: any): boolean
	return typeof(sdk) == "table"
		and typeof(sdk.registerPlugin) == "function"
		and typeof(sdk.unregisterPlugin) == "function"
		and typeof(sdk.getPlugins) == "function"
end

--- Registers the plugin with OpenChassis Core. Replaces a stale registration left by a
--- removed copy of this package (for example a `StarterGui` respawn clone) while rejecting
--- a live duplicate plugin ID.
function StarterPlugin.install(sdk: any): (boolean, string?)
	if not isCompatibleSdk(sdk) then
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

return table.freeze(StarterPlugin)
