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

Delete the `OpenChassisTelemetryDashboard` folder in Explorer. On the next Play the plugin is gone.
If it is deleted while a test session is running, the panel disappears within about 50 ms and the
plugin unregisters itself. The vehicle keeps driving unchanged either way.

## Notes

- The plugin registers when the place starts, before you sit; installing it during a running drive
  session takes effect the next time you enter a vehicle.
- Registering a second copy (same plugin id) logs a warning and is ignored.
- If `ReplicatedStorage.OpenChassis.Core` is missing, or its version is lower than `0.7.0`, a warning
  is logged and nothing is shown.
