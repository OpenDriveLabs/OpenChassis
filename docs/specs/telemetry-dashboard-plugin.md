# Spec: Standalone Telemetry Dashboard Plugin

- **Target Version:** `v0.8.0`
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Ship `packages/plugins/telemetry-dashboard` as a standalone `OpenChassis-TelemetryDashboard.rbxm`
built next to `OpenChassis.rbxm`. It is the reference plugin for installing OpenChassis extensions
through Roblox Studio without touching the runtime. While the local player drives, it shows live
vehicle speed (with unit), engine RPM and current gear taken from `PluginContext.telemetry`.

Out of scope: customisable layouts, imperial units, server-side plugins, hot-installing while a
`DriveSession` is already running (the plugin mounts on the next seat entry).

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs / API Reference** (fetched for this spec):
  - `LayerCollector.ResetOnSpawn: boolean` and `ScreenGui` (`DisplayOrder`, `IgnoreGuiInset`):
    https://create.roblox.com/docs/reference/engine/classes/LayerCollector and
    https://create.roblox.com/docs/reference/engine/classes/ScreenGui
  - `StarterPlayerScripts` (client scripts here are cloned into `PlayerScripts` on join):
    https://create.roblox.com/docs/reference/engine/classes/StarterPlayerScripts
  - Data model: `StarterGui` contents are copied into `Player.PlayerGui`, and on respawn the contents of
    `PlayerGui` are emptied and copied again; `StarterPlayerScripts` persist across respawns:
    https://create.roblox.com/docs/projects/data-model
  - `Instance:IsDescendantOf(ancestor)` (false once an instance is destroyed / unparented):
    https://create.roblox.com/docs/reference/engine/classes/Instance
  - `task.defer` (runs after the current code finishes; used to defer uninstall out of the physics
    hook loop): https://create.roblox.com/docs/reference/engine/libraries/task
  - `Player:LoadCharacterAsync()` (respawn used by the Studio verification; `LoadCharacter` is
    deprecated): https://create.roblox.com/docs/reference/engine/classes/Player
  - Studio client/server Explorer views for live removal:
    https://create.roblox.com/docs/studio/testing-modes- **SI / units:** 1 m/s = 3.6 km/h exactly (`Units.msToKmh` in `packages/physics/src/Units.luau`,
  tested in `packages/physics/tests/run.luau`). RPM is already reported in RPM by `TelemetrySnapshot`.
- **Existing OpenChassis code inspected:**
  - `packages/core/src/Shared/Types.luau` (`TelemetrySnapshot`, `PluginContext`, `VehiclePlugin`).
  - `packages/core/src/SDK/PluginHost.luau` (context creation, hook list, `copyTelemetry`, `destroy`).
  - `packages/core/src/SDK/PluginRegistry.luau` (`register` / `unregister`, `minCoreVersion` check).
  - `packages/core/src/Client/DriveSession.luau` L117-L176 (telemetry is refreshed only when at least
    one `onPhysicsStep` hook is registered; the host is destroyed with the session).
  - `packages/physics/src/Powertrain.luau` and `PowertrainShift.luau` (gear `-1` = reverse,
    `0` = neutral, `>= 1` = forward gear).

## 3. Model & Formulas (SI)
- `speedKmh = speedMs * 3.6`, displayed as rounded integer + literal unit `km/h`.
- `rpm` displayed as rounded integer, clamped to `>= 0`, with the unit `RPM`.
- Gear label: `-1 -> "R"`, `0 -> "N"`, `n >= 1 -> tostring(n)`.
- Non-finite (`NaN`, `Inf`) inputs render as `0` / `N`.
- UI refresh rate: 20 Hz (`UPDATE_INTERVAL_SEC = 0.05`). `RefreshClock` accumulates the hook `dt`,
  carries the remainder over (`acc -= interval`, `acc %= interval` if a huge `dt` left more than
  one interval) and compares with a `1e-9 s` tolerance, so the long-run rate is 20 Hz at 20, 60 and
  240 FPS (200 updates in 10 s, +1 for the immediate first update). Non-finite or negative `dt` is
  ignored. Text is only written when it changed.

## 4. Expected Behavior & Edge Cases
- **Declared core version:** plugin `id = "openchassis.telemetry-dashboard"`,
  `minCoreVersion = "0.7.0"` (first release with `PluginContext` telemetry) and the same value is
  stored in the `MinCoreVersion` attribute of the packaged folder so it is visible in Studio.
- **Lifecycle:** `Install.client` waits for `ReplicatedStorage.OpenChassis.Core`, registers the plugin
  through `SDK.registerPlugin`. The UI is created in `mount`, parented to `PlayerGui`, and destroyed
  through `ctx.cleanup` (seat exit, character removal or uninstall). Removal in Studio destroys the
  package scripts, which also kills their own connections, so removal is detected from the plugin's
  physics hook (it runs in core's context): once `Dashboard` is no longer a descendant of `game` the
  hook defers `uninstall`, which calls `SDK.unregisterPlugin` and cleans every mounted view. `mount`
  performs the same check, so a removed plugin never draws UI.
- **Respawn (`StarterGui` install):** Roblox empties `PlayerGui` on respawn and copies the folder
  again, so the old copy is destroyed and the new copy's `Install.client` finds its plugin id already
  registered. The registered plugin carries `owner` (its `Dashboard` module) and `dispose`; if
  `owner` is no longer a descendant of `game` the new copy disposes the stale registration and
  registers itself, otherwise (a live duplicate) it warns and stops. `StarterPlayerScripts` installs do
  not respawn. The old copy only unregisters if it is still the registered plugin.
- **Live removal vs edit-mode removal:** while playing, deleting the template under `StarterPlayerScripts`/`StarterGui` does
  not touch the running clone; the clone under `Players.<name>.PlayerScripts` or `.PlayerGui` (Client
  view) must be deleted. Both paths are documented in `docs/plugins/telemetry-dashboard.md`.
- **Removal:** with no registered plugin the host has zero hooks; `DriveSession` skips plugin
  evaluation and the vehicle drives exactly as without the plugin. No runtime file is edited.
- **Two places:** the same `.rbxm` is inserted in any place that contains OpenChassis; it has no
  place-specific paths, ids or assets.
- **Missing core / duplicate live id / incompatible core:** `warn` once and do nothing; never errors.
  `Dashboard.install` first checks that `SDK.registerPlugin`, `unregisterPlugin` and `getPlugins`
  exist (older cores export an `SDK` without them) and the core load itself is `pcall`-guarded.
- **Multi-FPS (20 / 60 / 240):** refresh uses the physics `dt` accumulator, formatting is pure.

## 5. Verification Plan (all passed)
1. **Static & Lune Unit Tests:** `packages/physics/tests/DashboardFormatTests.luau` covers speed
   conversion and unit text, RPM rounding/clamping, gear labels, non-finite guards and the
   `RefreshClock` cadence at 20 / 60 / 240 FPS (200..201 updates in 10 s) plus remainder carry and
   bad/huge `dt`.
2. **Build:** `umbilical build packages/plugins/telemetry-dashboard/default.project.json -o
   OpenChassis-TelemetryDashboard.rbxm` runs in `scripts/check.ps1`, CI and the release workflow.
3. **Studio, two places, same artifact** (hidden Studio, real client, `umbilical test --playtest`):
   `StarterPlayerScripts` and `StarterGui`. Drive, respawn, drive again (HUD live both times, exactly
   one registered plugin and one `ScreenGui`), delete the live clone, confirm the UI is gone, zero
   plugins registered and the vehicle still accelerates. The `StarterGui` run fails after respawn with
   the previous commit's artifact and passes with this one. Results are recorded in the PR.
4. **DriveBench:** the dashboard installs an `onPhysicsStep` hook, which turns on the plugin telemetry
   and modifier path in `DriveSession`. The full suite is run with the plugin loaded:
   `.\scripts\drivebench.ps1 -WithDashboard` (project `apps/demo-place/with-dashboard.project.json`),
   plus the standard `.\scripts\drivebench.ps1`; both must be 24/24.