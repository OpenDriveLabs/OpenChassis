# Architecture Overview

## System Data Flow

```text
[Workspace Vehicle Model] (Tag: "Vehicle", Attribute: TuneId, Attachments only — ZERO scripts)
          │
          ▼
[VehicleRegistry (packages/core)] ──► Loads shared Tune from ReplicatedStorage
          │
          ├──► Local Owner Simulation Loop (PreSimulation -> FixedTimestep Accumulator)
          │       ├── Input Action System (IAS) -> Throttle / Brake / Steer / Clutch / Gears
          │       ├── Shapecast Ground Probe -> Hit Distance, Normal, Enum.Material, Wetness
          │       ├── packages/physics (Pure Luau --!strict --!native --!optimize 2)
          │       │      ├── Suspension Solver (Hz/Ratio, Bump/Rebound, ARB, Camber, Ackermann)
          │       │      ├── Tire Solver (Pacejka, Combined Slip, Load Sensitivity, ω)
          │       │      ├── Powertrain (Torque Curve, Turbo, Clutch, M/A/DCT)
          │       │      └── Assists (ABS, TCS, ESC, Launch Control)
          │       └── ApplyImpulseAtPosition + PreRender Visual Wheel Interpolation
          │
          ├──► Snapshot Replicator (20 Hz UnreliableRemoteEvent + binary buffer)
          │       └── Remote Clients: 100 ms Playback Buffer -> PreRender lerp/slerp -> BulkMoveTo
          │
          └──► PluginContext SDK
                  ├── ctx.input (IAS), ctx.audio (Audio API), ctx.network (Core bus)
                  ├── ctx.telemetry (Read-only snapshot)
                  └── ctx.hooks (Controlled physics modifiers)
```

## Package Responsibilities
- **`packages/physics`**: Deterministic, pure Luau simulation math. Never imports `game`, `workspace`, or Roblox `Instance` types. Runs identically in Lune and Roblox.
- **`packages/core`**: Roblox runtime bridge (`VehicleRegistry`, `Shapecast`, `ApplyImpulseAtPosition`, `UnreliableRemoteEvent` + `buffer` codec, `IAS`, `Audio API`, `PluginContext`).
- **`packages/plugins`**: Official reference plugins built exclusively through `PluginContext`.
