# Architecture Overview

OpenChassis follows **Clean Layered + Data-Oriented Design (DOD) + Single-Entrypoint Micro-Modules** ([ADR-0005](../adr/0005-clean-layered-dod-architecture.md)).

## System Data Flow

```text
[Workspace/Vehicles/<Car>] (Tag: "Vehicle", Attribute: TuneId, Attachments only — ZERO scripts)
          │
          ▼
[Bootstrap.server.luau / Bootstrap.client.luau] (Single Entrypoint)
          │
          ▼
[VehicleRegistry (Core/Server & Core/Client)] ──► Loads shared Tune from ReplicatedStorage
          │
          ├──► Local Owner Simulation Loop (PreSimulation -> FixedTimestep Accumulator)
          │       ├── Input Action System (IAS) -> Throttle / Brake / Steer / Clutch / Gears
          │       ├── Shapecast Ground Probe -> Hit Distance, Normal, Enum.Material, Wetness
          │       ├── packages/physics (Pure DOD Luau --!strict --!native --!optimize 2)
          │       │      ├── Suspension Solver (Hz/Ratio, Bump/Rebound, ARB, Camber, Ackermann)
          │       │      ├── Tire Solver (Pacejka, Combined Slip, Load Sensitivity, ω)
          │       │      ├── Powertrain (Torque Curve, Turbo, Clutch, M/A/DCT)
          │       │      └── Assists (ABS, TCS, ESC, Launch Control)
          │       └── ApplyImpulseAtPosition + PreRender Visual Wheel Interpolation
          │
          ├──► Snapshot Replicator (20 Hz UnreliableRemoteEvent + binary buffer)
          │       └── Remote Clients: 100 ms Playback Buffer -> PreRender lerp/slerp -> BulkMoveTo
          │
          └──► PluginContext SDK (Core/SDK)
                  ├── ctx.input (IAS), ctx.audio (Audio API), ctx.network (Core bus)
                  ├── ctx.telemetry (Read-only snapshot)
                  └── ctx.hooks (Controlled physics modifiers)
```

## Roblox DataModel & Package Layers
- **`ReplicatedStorage/OpenChassis/Physics` (`packages/physics/src`)**: Deterministic, pure DOD Luau simulation math (flat `export type` records + pure functions, zero `setmetatable`, zero Roblox `Instance` types). Runs identically in Lune and Roblox.
- **`ReplicatedStorage/OpenChassis/Core` (`packages/core/src`)**: Layered Roblox runtime (`Shared/`, `Server/`, `Client/`, `SDK/`).
- **`ServerScriptService/OpenChassisServer` (`apps/demo-place/src/server`)**: Single server `Bootstrap.server.luau` + procedural `TestTrackBuilder` + `DriveBench`.
- **`StarterPlayerScripts/OpenChassisClient` (`apps/demo-place/src/client`)**: Single client `Bootstrap.client.luau`.
- **`packages/plugins`**: Official reference plugins built exclusively through `PluginContext`.
