# OpenChassis Official Plugins

Official reference plugins will be implemented here in **Phase 4 (`v0.5.0`)** on top of the typed `PluginContext` SDK:

- **Telemetry HUD** (`ctx.telemetry` + `ctx.input`)
- **Engine & Tire Audio** (`ctx.audio` via Roblox Audio API + `ctx.telemetry`)

All plugins must declare `minCoreVersion` and never create standalone `RemoteEvent`, `Sound`, or raw input bindings.
