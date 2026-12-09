# Telemetry Dashboard plugin

`OpenChassis-TelemetryDashboard.rbxm` is a standalone reference plugin. While you drive it shows,
bottom right, the live **speed** (`km/h`), **engine RPM** and **gear** (`R`, `N`, `1`...) read from
`PluginContext.telemetry`. It declares `minCoreVersion = "0.7.0"` (also stored in the
`MinCoreVersion` attribute of the package folder). Spec: `docs/specs/telemetry-dashboard-plugin.md`.

The artifact is attached to every GitHub Release next to `OpenChassis.rbxm`, and built from
`packages/plugins/telemetry-dashboard` with:

```powershell
umbilical build packages/plugins/telemetry-dashboard/default.project.json -o OpenChassis-TelemetryDashboard.rbxm
```

## Install (Roblox Studio)

Prerequisite: the place already contains OpenChassis at `ReplicatedStorage.OpenChassis`
(`Core` and `Physics` inside) and a tagged vehicle.

1. Download `OpenChassis-TelemetryDashboard.rbxm` from the release.
2. In Studio, open the **Explorer**, right-click **StarterPlayer > StarterPlayerScripts** and choose
   **Insert from File...**, then pick the `.rbxm`. A folder `OpenChassisTelemetryDashboard` appears.
3. Press **Play** and sit in a vehicle. The panel appears when the drive session starts.

The same file works in any other place: repeat the steps there. (`StarterGui` also works; any
client-side container that runs `LocalScript`s is fine.) Nothing in the OpenChassis runtime is edited.

## Remove

**In edit mode (not playing)**: in Explorer, delete the `OpenChassisTelemetryDashboard` folder from
where you inserted it (`StarterPlayer > StarterPlayerScripts`, or `StarterGui`). On the next Play the
plugin is gone and no UI is created.

**While playing (live removal)**: the folder in `StarterPlayerScripts` / `StarterGui` is only the
template; the running copy is a clone owned by the local player, so deleting the template does not
affect the current session. In the Test tab switch the Explorer to the **Client** view and delete the
running clone instead:

- installed under `StarterPlayerScripts`: `Players > <your name> > PlayerScripts > OpenChassisTelemetryDashboard`
- installed under `StarterGui`: `Players > <your name> > PlayerGui > OpenChassisTelemetryDashboard`
  (the HUD itself is the `ScreenGui` with the same name in `PlayerGui`; delete the `Folder`)

Within about 50 ms the HUD disappears and the plugin unregisters itself. The vehicle keeps driving
unchanged, with or without a live removal.

## Notes

- The plugin registers when the place starts, before you sit; installing it during a running drive
  session takes effect the next time you enter a vehicle.
- If installed under `StarterGui`, Roblox empties `PlayerGui` on respawn and copies `StarterGui` again;
  the new copy replaces the registration left by the removed one, so the HUD returns when you re-enter a vehicle.
- Registering a second live copy (same plugin id) logs a warning and is ignored.
- Cores older than the plugin SDK (no `SDK.registerPlugin`) log one warning and the plugin does nothing.
- If `ReplicatedStorage.OpenChassis.Core` is missing, or its version is lower than `0.7.0`, a warning
  is logged and nothing is shown.

## Verification

- `.\scripts\check.ps1` (includes the 20 / 60 / 240 FPS refresh-cadence test).
- `.\scripts\drivebench.ps1 -WithDashboard` runs the full DriveBench with the plugin loaded in the test place.
- Studio, same artifact in two places (`StarterPlayerScripts` and `StarterGui`): drive, respawn, drive again, then remove the live clone and keep driving. Results are recorded in the PR.
