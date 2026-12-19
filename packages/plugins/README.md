# OpenChassis Plugins

Standalone plugins and templates built on the typed `PluginContext` SDK. Official release
plugins each have their own `default.project.json` and build into separate `.rbxm` files
attached to GitHub Releases.

| Plugin | Artifact | Docs |
| --- | --- | --- |
| `telemetry-dashboard` | `OpenChassis-TelemetryDashboard.rbxm` | [Telemetry Dashboard Guide](../../docs/plugins/telemetry-dashboard.md) |
| `ignition` | `OpenChassis-Ignition.rbxm` | [Ignition Plugin Guide](../../docs/plugins/ignition.md) |
| `starter-template` | Local template (`default.project.json`) | [Starter Template Guide](./starter-template/README.md) |

The official audio and nitrous plugins ship inside core at `packages/core/src/SDK/OfficialPlugins/`
(`EngineAudioPlugin`, `NitrousBoostPlugin`).

All plugins must declare `minCoreVersion` and never create standalone `RemoteEvent`, `Sound`, or raw input bindings.
