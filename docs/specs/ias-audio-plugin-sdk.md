# Phase 6: Native IAS, Roblox Audio API & PluginContext SDK (`v0.7.0`)

- **Status:** Implemented
- **Owner:** OpenDriveLabs
- **Related ADR:** `docs/adr/0004-snapshot-replication-and-plugin-sdk.md`

## 1. Overview
Phase 6 replaces raw legacy `UserInputService` driving key handling and ad-hoc `Sound` objects with Roblox's modern **Input Action System (IAS)** and node-based **Audio API**, and introduces the typed **`PluginContext` SDK** so plugins can extend vehicles cleanly without creating unmanaged remotes, inputs, or sounds.

## 2. Native Input Action System (`InputActionRig` & `InputController`)
- `InputContext` (`Name = "OpenChassisDriving"`, `Priority = 1000`, `Enabled = true`) parented under `Players.LocalPlayer` (or `Workspace` fallback in server/test harnesses).
- Standard `InputAction` instances mapped from `tune.Controls` via `InputBinding`:
  - `Throttle` (`Enum.InputActionType.Direction1D`, `W` / `Up` / `ButtonR2`)
  - `Brake` (`Enum.InputActionType.Direction1D`, `S` / `Down` / `ButtonL2`)
  - `Steer` (`Enum.InputActionType.Direction1D`, `D`/`Right` as `Up`, `A`/`Left` as `Down`, plus `Thumbstick1`)
  - `Bool` actions: `ShiftUp`, `ShiftDown`, `Clutch`, `PBrake`, `ToggleTransMode`, `ToggleTCS`, `ToggleABS`, `ToggleCS`, `ToggleMouseDrive`
- Runtime rebinding via `inputRig.rebind(actionName, keyCode)` and plugin-scoped action creation via `ctx.input.addAction(name, actionType, keyCode)`.
- Chat/TextBox focus automatically disables `InputContext.Enabled` and clears active axes.

## 3. Modern Roblox Audio API (`AudioRig`)
- Zero legacy `Sound` instances.
- Per-vehicle 3D node graph parented on `#Weight`:
  - Per-channel `AudioPlayer` (`Asset`, `PlaybackSpeed`, `Volume`, `Looping`) -> channel `AudioFader` (`"Engine"`, `"Tires"`, `"Effects"`) -> master `AudioFader` -> `AudioEmitter` via `Wire` (`SourceInstance` / `TargetInstance`).

## 4. Typed `PluginContext` SDK
- `SDK.registerPlugin(plugin: VehiclePlugin)` enforces unique non-empty `id` and `Version.satisfiesMinVersion(plugin.minCoreVersion)`.
- Mounted plugins receive a session-scoped `PluginContext`:
  - `vehicleId`, `tuneId`, `model`, `telemetry` (live read-only `TelemetrySnapshot`), `input` (`addAction`, `rebind`, `getState`), `audio` (`createPlayer`, `setChannelVolume`), `network` (scoped channel bus), `hooks.onPhysicsStep(fn)`, and LIFO `cleanup`.
- `PluginRegistry.clampModifiers(mods, maxExtraForceN)` clamps `torqueMultiplier` (`[0.1, 2.0]`), `brakeBiasOffset` (`[-0.25, 0.25]`), `rideHeightOffsetMeters` (`[-0.12, 0.12]`), and `extraForceWorld` magnitude (`<= maxExtraForceN`), guarding against `NaN`/`Inf`.
- Official opt-in plugins: `SDK.OfficialPlugins.EngineAudioPlugin` and `SDK.OfficialPlugins.NitrousBoostPlugin`.

## 5. Verification Plan
1. **Lune Unit Tests (`SdkTests.luau`):** Registration validation, duplicate rejection, `minCoreVersion` rejection, LIFO `PluginCleanup`, and extreme/`NaN` clamping in `clampModifiers`.
2. **Studio Headless Proving Ground (`DriveBench`):** `Phase6SdkCheck` verifies IAS (`InputContext`/`InputAction`/`InputBinding`), Audio API (`AudioEmitter`/`AudioFader`/`AudioPlayer`/`Wire`, zero `Sound`), `SDK` version enforcement, and official plugins alongside all 23 existing checks.
