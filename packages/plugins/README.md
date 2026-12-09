# OpenChassis Plugins

Standalone plugins built on the typed `PluginContext` SDK. Each one has its own
`default.project.json` and is built into a separate `.rbxm` attached to GitHub Releases.

| Plugin | Artifact | Docs |
| --- | --- | --- |
| `telemetry-dashboard` | `OpenChassis-TelemetryDashboard.rbxm` | `docs/plugins/telemetry-dashboard.md` |

The official audio and nitrous plugins ship inside core at `packages/core/src/SDK/OfficialPlugins/`
(`EngineAudioPlugin`, `NitrousBoostPlugin`).

All plugins must declare `minCoreVersion` and never create standalone `RemoteEvent`, `Sound`, or raw input bindings.
