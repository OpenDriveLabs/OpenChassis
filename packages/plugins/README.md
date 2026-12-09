# OpenChassis Plugins

Reserved for standalone plugins built on the typed `PluginContext` SDK.

The official plugins currently ship inside core at `packages/core/src/SDK/OfficialPlugins/`
(`EngineAudioPlugin`, `NitrousBoostPlugin`).

All plugins must declare `minCoreVersion` and never create standalone `RemoteEvent`, `Sound`, or raw input bindings.
