# Plugin SDK Developer Guide (v1.0.0)

The OpenChassis Plugin SDK lets you add custom vehicle features—audio layers, boost systems, ignition state machines, HUDs, or active aero—without editing core modules or placing scripts inside vehicle models.

All runtime plugins interact exclusively through a session-scoped **`PluginContext`** (`ctx`) created by `PluginHost` when the local player enters a vehicle and destroyed cleanly when the drive session ends.

---

## 1. Architecture & Registration

Access the SDK through `ReplicatedStorage.OpenChassis.Core`:

```luau
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage.OpenChassis.Core)
local SDK = Core.SDK
```

### SDK Exports (`packages/core/src/SDK/init.luau`)

| Function / Table | Signature | Purpose |
|---|---|---|
| `SDK.registerPlugin` | `(plugin: VehiclePlugin) -> (boolean, string?)` | Validates `id` and `minCoreVersion`, then registers the plugin |
| `SDK.unregisterPlugin` | `(pluginId: string) -> boolean` | Removes a registered plugin by `id` |
| `SDK.getPlugins` | `() -> { VehiclePlugin }` | Returns a cloned array of all registered plugins |
| `SDK.clearPlugins` | `() -> ()` | Unregisters all plugins (primarily for tests/teardown) |
| `SDK.OfficialPlugins` | `{ EngineAudioPlugin, NitrousBoostPlugin }` | Built-in opt-in reference plugins |

### `VehiclePlugin` Contract (`Shared/Types.luau`)

```luau
export type VehiclePlugin = {
	id: string,
	minCoreVersion: string,
	mount: (context: PluginContext) -> (),
}
```

- **`id`**: Non-empty, globally unique string (recommended format: `"namespace.feature"`, e.g. `"mygame.overboost"`). Duplicate IDs are rejected with `(false, "Duplicate plugin id '...'")`.
- **`minCoreVersion`**: Minimum required core SemVer string (e.g. `"0.8.0"` or `"1.0.0"`).
- **`mount(ctx)`**: Called once per `DriveSession` start inside `pcall`. If `mount` throws, `PluginHost` logs a warning and isolates the failure so the vehicle and other plugins keep running.

---

## 2. `minCoreVersion` Enforcement

`PluginRegistry.register` checks `Version.satisfiesMinVersion(plugin.minCoreVersion)` against `Core.Version.STRING` using extended SemVer 2.0 comparison (`packages/core/src/Shared/Version.luau`):

- **Channel precedence:** `canary < alpha < beta < rc < stable` (build metadata after `+` is ignored during comparison).
- **Rejection:** If `minCoreVersion` is malformed or higher than the installed core version, `SDK.registerPlugin` returns `(false, "Plugin '<id>' requires core version >= <min> (current <cur>)")` and does not register the plugin.
- Always check `(ok, err)` in your loader script and log a descriptive warning if `not ok`.

---

## 3. `PluginContext` API Reference

Every mounted plugin receives a `PluginContext` (`packages/core/src/Shared/Types.luau` & `SDK/PluginHost.luau`):

```luau
export type PluginContext = {
	vehicleId: string,
	tuneId: string,
	model: Model,
	telemetry: TelemetrySnapshot,
	input: PluginInputApi,
	audio: PluginAudioApi,
	network: PluginNetworkApi,
	hooks: PluginHooksApi,
	cleanup: PluginCleanup,
}
```

### Session Metadata

- `ctx.vehicleId: string` — Network vehicle ID (`OpenChassisNetId` attribute, falling back to `model.Name`).
- `ctx.tuneId: string` — Active `TuneId` string attribute on the vehicle `Model`.
- `ctx.model: Model` — The active vehicle `Model` (treat as read-only; do not mutate physics parts or inject scripts).

### `ctx.telemetry` (`TelemetrySnapshot`)

Live read-only snapshot refreshed immediately before physics hooks run on every simulation step:

| Field | Type | Unit / Range |
|---|---|---|
| `speedMs` | `number` | Chassis speed in `m/s` (`km/h = speedMs * 3.6`) |
| `engineRpm` | `number` | Current engine RPM |
| `gear` | `number` | `-1` (Reverse), `0` (Neutral), `1..N` (forward gears) |
| `throttle` | `number` | Smoothed throttle output `[0, 1]` |
| `brake` | `number` | Smoothed brake output `[0, 1]` |
| `steerAngleRad` | `number` | Center front wheel steer angle in `rad` |
| `absActive` / `tcsActive` / `escActive` | `boolean` | Active state of ABS, TCS, and ESC assists |

### `ctx.input` (`PluginInputApi`)

Backed by Roblox's native **Input Action System (IAS)** under the session's `InputContext` (`"OpenChassisDriving"`), which automatically disables input while a chat or `TextBox` has focus:

- `ctx.input.addAction(name: string, actionType: Enum.InputActionType, keyCode: Enum.KeyCode?): InputAction`
  Creates (or returns existing) `InputAction` scoped to the driving session and optionally binds a primary `KeyCode`.
- `ctx.input.rebind(actionName: string, keyCode: Enum.KeyCode): boolean`
  Rebinds an action's primary `InputBinding` at runtime. Returns `false` if the action does not exist or the session is destroyed.
- `ctx.input.getState(actionName: string): any`
  Reads `action:GetState()` for any built-in or plugin-added action (returns `nil` if missing).

### `ctx.audio` (`PluginAudioApi`)

Backed by Roblox's modern node-based **Audio API** (`AudioPlayer` → channel `AudioFader` → `MasterFader` → `AudioEmitter` parented on `#Weight`). Never create legacy `Sound` instances.

- `AudioChannel = "Engine" | "Tires" | "Effects"`
- `ctx.audio.createPlayer(channel: AudioChannel, assetId: string, looping: boolean?): AudioPlayer`
  Creates a wired `AudioPlayer` and **automatically registers** `:Stop()` + `:Destroy()` on `ctx.cleanup`.
- `ctx.audio.setChannelVolume(channel: AudioChannel, volume: number)`
  Adjusts the channel `AudioFader` volume (clamped to `[0, 2]`).

### `ctx.network` (`PluginNetworkApi`)

Session-scoped event bus (`OpenChassisPluginBus` `BindableEvent` channels) for decoupled plugin-to-plugin messaging without creating unmanaged remotes:

- `ctx.network.send(channel: string, payload: unknown)` — Fires `payload` on the named channel.
- `ctx.network.onReceive(channel: string, handler: (payload: unknown) -> ()): RBXScriptConnection` — Subscribes to `channel` and **automatically registers** the connection with `ctx.cleanup`.

### `ctx.hooks` (`PluginHooksApi`)

- `ctx.hooks.onPhysicsStep(fn: PhysicsHookFn): () -> ()`
  Registers a callback invoked on each `RunService.PreSimulation` step:
  ```luau
  export type PhysicsHookFn = (
      telemetry: TelemetrySnapshot,
      dt: number,
      outModifiers: PhysicsModifiers
  ) -> ()
  ```
  Returns an idempotent manual disconnect callback and **automatically registers** removal with `ctx.cleanup`. Each hook runs inside `pcall`.

### `ctx.cleanup` (`PluginCleanup`)

Deterministic teardown registry executed automatically by `PluginHost.destroy()` when the driver exits the seat, respawns, or the vehicle is removed:

- `ctx.cleanup:add(taskItem: (() -> ()) | RBXScriptConnection)` — Registers a cleanup callback or Roblox connection.
- `ctx.cleanup:clean()` — Runs registered tasks in strict **LIFO** (last-in, first-out) order with `pcall` protection.

---

## 4. `PhysicsModifiers` & Safety Clamps

Before every physics step, `PluginHost.evaluateModifiers` resets `outModifiers` via `PluginRegistry.resetModifiers`, runs every registered `onPhysicsStep` hook in order, and enforces hard bounds via `PluginRegistry.clampModifiers(outModifiers, maxExtraForceN)`.

| Field | Type | Reset Default | Hard Clamp | `NaN` / `Inf` Fallback |
|---|---|---|---|---|
| `torqueMultiplier` | `number` | `1` | `[0.1, 2.0]` | `1` |
| `brakeBiasOffset` | `number` | `0` | `[-0.25, 0.25]` | `0` |
| `rideHeightOffsetMeters` | `number` | `0` | `[-0.12, 0.12]` | `0` |
| `extraForceWorld` | `vector?` | `nil` | Magnitude `<= maxExtraForceN` (default **`12000` N**) | Per-axis `0` |

**Composition rule:** Always compose relative to existing modifier values so multiple plugins cooperate cleanly:
- Multiply torque: `out.torqueMultiplier *= 1.25` (not `= 1.25`)
- Add brake bias offset: `out.brakeBiasOffset += 0.05`
- Add extra world force rather than blindly replacing `out.extraForceWorld` if non-nil.

---

## 5. Minimal Working Plugin Example

The example below implements a clean, `--!strict` **Pit-Lane Speed Limiter** plugin using `ctx.input`, `ctx.audio`, `ctx.network`, `ctx.hooks`, `ctx.telemetry`, and `ctx.cleanup`.

### `PitLimiterPlugin.luau` (`ModuleScript`)

```luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage.OpenChassis.Core)

type PluginContext = Core.PluginContext
type PhysicsModifiers = Core.PhysicsModifiers
type TelemetrySnapshot = Core.TelemetrySnapshot
type VehiclePlugin = Core.VehiclePlugin

local LIMIT_SPEED_MS = 22.22 -- 80 km/h
local CHIME_ASSET = "rbxassetid://9112854440"

local PitLimiterPlugin: VehiclePlugin = {
	id = "example.pit-limiter",
	minCoreVersion = "0.8.0",
	mount = function(ctx: PluginContext)
		local toggleAction =
			ctx.input.addAction("PitLimiterToggle", Enum.InputActionType.Bool, Enum.KeyCode.L)
		local chime = ctx.audio.createPlayer("Effects", CHIME_ASSET, false)
		chime.Volume = 0.35

		local limiterActive = false
		local wasPressed = false

		-- Listen for status updates on the session bus (auto-cleaned on session end)
		ctx.network.onReceive("pit-limiter:state", function(payload: unknown)
			if payload == true then
				chime:Play()
			end
		end)

		-- Hot-path hook: zero yields, zero table allocations
		ctx.hooks.onPhysicsStep(
			function(telemetry: TelemetrySnapshot, _dt: number, out: PhysicsModifiers)
				local pressed = toggleAction:GetState() == true
				if pressed and not wasPressed then
					limiterActive = not limiterActive
					ctx.network.send("pit-limiter:state", limiterActive)
				end
				wasPressed = pressed

				if limiterActive and telemetry.speedMs > LIMIT_SPEED_MS then
					-- Smoothly taper engine torque above the pit speed limit
					local over = math.clamp((telemetry.speedMs - LIMIT_SPEED_MS) / 3.0, 0, 1)
					out.torqueMultiplier *= (1 - 0.85 * over)
				end
			end
		)

		-- Custom teardown runs in LIFO order when the driver exits or respawns
		ctx.cleanup:add(function()
			limiterActive = false
		end)
	end,
}

return table.freeze(PitLimiterPlugin)
```

### Registering from a Client Loader (`LocalScript` in `StarterPlayerScripts`)

```luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage.OpenChassis.Core)
local PitLimiterPlugin = require(script.Parent.PitLimiterPlugin)

local ok, err = Core.SDK.registerPlugin(PitLimiterPlugin)
if not ok then
	warn("[PitLimiter] Failed to register plugin:", err)
	return
end

-- Unregister cleanly if the plugin folder is removed at runtime
script.Destroying:Connect(function()
	Core.SDK.unregisterPlugin(PitLimiterPlugin.id)
end)
```

---

## 6. Best Practices & Packaging

- **Zero yields in `onPhysicsStep`:** Hooks run synchronously inside `RunService.PreSimulation`. Never call `task.wait`, `WaitForChild`, or remote invokes inside a physics hook.
- **Zero per-step allocations:** Pre-allocate state outside `onPhysicsStep` so plugins do not add GC pressure to the 60 Hz simulation budget.
- **Do not bypass `PluginContext`:** Use `ctx.input` instead of raw `UserInputService`, `ctx.audio` instead of legacy `Sound`, and `ctx.cleanup` for any UI or auxiliary instances you create.
- **Reference implementations:** Inspect `packages/core/src/SDK/OfficialPlugins/EngineAudioPlugin.luau`, `NitrousBoostPlugin.luau`, and the standalone `.rbxm` packaging pattern in `packages/plugins/telemetry-dashboard` (documented in [Telemetry Dashboard Plugin](../plugins/telemetry-dashboard.md)).
