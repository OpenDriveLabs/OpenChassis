--!strict

local DashboardView = require("./DashboardView")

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

type SdkLike = {
	registerPlugin: (plugin: any) -> (boolean, string?),
	unregisterPlugin: (pluginId: string) -> boolean,
}

local PLUGIN_ID = "openchassis.telemetry-dashboard"
local MIN_CORE_VERSION = "0.7.0"
local UPDATE_INTERVAL_SEC = 0.05

local mounted: { [CleanupLike]: boolean } = {}
local installedSdk: SdkLike? = nil
local uninstalling = false

local Dashboard = {}

-- Deleting the package folder in Studio destroys the scripts that were running here, so this
-- module cannot rely on its own connections to notice. Plugin hooks run in core's context, so
-- they check whether this module is still in the DataModel instead.
--- Unregisters the plugin and removes every live dashboard (and its physics hook).
function Dashboard.uninstall()
	local sdk = installedSdk
	installedSdk = nil
	if sdk ~= nil then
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
	task.defer(Dashboard.uninstall)
end

Dashboard.ID = PLUGIN_ID
Dashboard.MIN_CORE_VERSION = MIN_CORE_VERSION

Dashboard.plugin = table.freeze({
	id = PLUGIN_ID,
	minCoreVersion = MIN_CORE_VERSION,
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
		local accumulator = UPDATE_INTERVAL_SEC
		ctx.hooks.onPhysicsStep(function(telemetry: TelemetryLike, dt: number, _out: any)
			accumulator += dt
			if accumulator >= UPDATE_INTERVAL_SEC then
				accumulator = 0
				if removedFromDataModel() then
					scheduleUninstall()
					return
				end
				view.update(telemetry)
			end
		end)
	end,
})

function Dashboard.install(sdk: SdkLike): (boolean, string?)
	local ok, err = sdk.registerPlugin(Dashboard.plugin)
	if ok then
		installedSdk = sdk
		uninstalling = false
	end
	return ok, err
end

return table.freeze(Dashboard)
