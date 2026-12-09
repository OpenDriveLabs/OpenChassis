# Spec: Standalone Telemetry Dashboard Plugin

- **Target Version:** `v0.8.0`
- **Status:** Approved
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
- **SI / units:** 1 m/s = 3.6 km/h exactly (`Units.msToKmh` in `packages/physics/src/Units.luau`,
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
- UI refresh rate: 20 Hz (`UPDATE_INTERVAL_SEC = 0.05`), accumulated from the hook `dt`, so
  behaviour does not depend on the frame rate. Text is only written when it changed.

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
- **Removal:** with no registered plugin the host has zero hooks; `DriveSession` skips plugin
  evaluation and the vehicle drives exactly as without the plugin. No runtime file is edited.
- **Two places:** the same `.rbxm` is inserted in any place that contains OpenChassis; it has no
  place-specific paths, ids or assets.
- **Missing core / duplicate id / incompatible core:** `warn` once and do nothing; never errors.
- **Multi-FPS (20 / 60 / 240):** refresh uses the physics `dt` accumulator, formatting is pure.

## 5. Verification Plan
1. **Static & Lune Unit Tests:** `packages/physics/tests/DashboardFormatTests.luau` covers speed
   conversion and unit text, RPM rounding/clamping, gear labels and non-finite guards.
2. **Build:** `umbilical build packages/plugins/telemetry-dashboard/default.project.json -o
   OpenChassis-TelemetryDashboard.rbxm` runs in `scripts/check.ps1`, CI and the release workflow.
3. **Studio, two places:** build the `.rbxm`, insert it into two different places that contain
   OpenChassis (steps in `docs/plugins/telemetry-dashboard.md`), drive, then remove it and confirm the
   UI is gone and the vehicle is still drivable. Results are recorded in the PR.
4. **DriveBench:** no runtime or physics file changes, so the 24 scenarios are unaffected.
