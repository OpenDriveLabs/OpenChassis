--!strict

local DashboardView = require("./DashboardView")
local RefreshClock = require("./RefreshClock")

type TelemetryLike = DashboardView.TelemetryLike

type CleanupLike = {
	add: (self: CleanupLike, taskItem: (() -> ()) | RBXScriptConnection) -> (),
	clean: (self: CleanupLike) -> (),
}

-- Structural subset of the core `PluginContext`; the real context satisfies it.
type DashboardContext = {
	telemetry: TelemetryLike,
	hooks: {
		onPhysicsStep: (fn: (telemetry: any, dt: number, out: any) -> ()) -> () -> (),
	},
	cleanup: CleanupLike,
}

-- A registered plugin as seen through `SDK.getPlugins()`. `owner` and `dispose` are extra fields
-- of this plugin only; other plugins simply lack them.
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

local PLUGIN_ID = "openchassis.telemetry-dashboard"
local MIN_CORE_VERSION = "0.7.0"
local UPDATE_INTERVAL_SEC = 0.05

local mounted: { [CleanupLike]: boolean } = {}
local installedSdk: SdkLike? = nil
local uninstalling = false
local ownPlugin: any = nil -- assigned below; uninstall needs it before the table exists

local Dashboard = {}

local function findRegistered(sdk: SdkLike, plugin: any): RegisteredPlugin?
	for _, registered in sdk.getPlugins() do
		if (registered :: any) == plugin then
			return registered
		end
	end
	return nil
end

--- Unregisters this copy (only if it is the one registered) and removes every live dashboard
--- it mounted, including their physics hooks.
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

-- Deleting the package folder (or Roblox replacing it, as it does for `StarterGui` copies on
-- respawn) destroys the scripts that were running here, so this module cannot rely on its own
-- connections to notice. Plugin hooks run in core's context, so they check whether this module
-- is still in the DataModel instead.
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

Dashboard.ID = PLUGIN_ID
Dashboard.MIN_CORE_VERSION = MIN_CORE_VERSION
Dashboard.uninstall = uninstall

ownPlugin = table.freeze({
	id = PLUGIN_ID,
	minCoreVersion = MIN_CORE_VERSION,
	owner = script :: Instance,
	dispose = uninstall,
	mount = function(ctx: DashboardContext)
		if removedFromDataModel() then
			scheduleUninstall()
			return
		end
		local view = DashboardView.create()
		if view == nil then
			return
		end

		local cleanup = ctx.cleanup
		mounted[cleanup] = true
		cleanup:add(function()
			mounted[cleanup] = nil
			view.destroy()
		end)

		-- Telemetry only refreshes while a physics hook is registered, so the hook also
		-- drives the (throttled) UI update. It never writes to the PhysicsModifiers.
		local clock = RefreshClock.create(UPDATE_INTERVAL_SEC)
		ctx.hooks.onPhysicsStep(function(telemetry: TelemetryLike, dt: number, _out: any)
			if not clock.step(dt) then
				return
			end
			if removedFromDataModel() then
				scheduleUninstall()
				return
			end
			view.update(telemetry)
		end)
	end,
})

Dashboard.plugin = ownPlugin

local function isCompatible(sdk: any): boolean
	return typeof(sdk) == "table"
		and typeof(sdk.registerPlugin) == "function"
		and typeof(sdk.unregisterPlugin) == "function"
		and typeof(sdk.getPlugins) == "function"
end

--- Registers the plugin. A registration left by a removed copy of this same package (for example
--- the previous `StarterGui` clone after a respawn) is replaced; a live duplicate is rejected.
function Dashboard.install(sdk: any): (boolean, string?)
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

return table.freeze(Dashboard)
