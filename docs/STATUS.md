# OpenChassis Status Dashboard

- **Current Version:** `0.2.1` (Phase 1 + Automated Proving Ground & Umbilical-First Virtual Driver Harness)
- **Active Phase:** Phase 1 Completed — Ready for Phase 2 (`Basic Shapecast Suspension`)
- **Target Next Milestone:** `v0.3.0` (Phase 2 — Basic Shapecast Suspension)

## Milestone Tracker

| Phase | Target Version | Status | Deliverable |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Umbilical/Luau LSP/Selene/StyLua/Lune/Pesde, CI/Release/Docs workflows, ADRs `0001`–`0004`, research spec template, A-Chassis `v1.7.2-stable` imported |
| **Phase 1 — Clean Car via Umbilical** | `v0.2.0` -> `v0.2.1` | Completed | Verified spec (`phase1-clean-car.md`), `VehicleRegistry` (`CollectionService` `"Vehicle"` + `"TuneId"` + streaming retry), typed `--!strict` `Tune` schema, decoupled server/client runtime, zero-script `DemoCar.rbxmx`, infinite tiled Proving Ground + 5-maneuver Virtual Driver `DriveBench` (`v0.2.1`) |
| **Phase 2 — Basic Shapecast Suspension** | `v0.3.0` | Planned | Spec + pure SI spring/damper/energy-cap in Lune (20/60/240 FPS) + `Shapecast` & `ApplyImpulseAtPosition` running on the demo car in Studio |
| **Phase 3 — Basic Tires, Steering & Powertrain** | `v0.4.0` | Planned | Spec + basic longitudinal/lateral tire force, steering, braking, and simple engine/gearbox driving cleanly in Studio |
| **Phase 4 — Simcade Physics Depth** | `v0.5.0` | Planned | Spec + Pacejka Combined Slip, Load Sensitivity, wheel `ω`, Bump/Rebound, ARB, Camber/Ackermann, M/A/DCT + Turbo, `SurfaceMap`, ABS/TCS/ESC |
| **Phase 5 — Smooth Multiplayer** | `v0.6.0` | Planned | Spec + 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots, 100 ms playback buffer, `BulkMoveTo`, `CollisionMode` |
| **Phase 6 — IAS, Audio & Plugin SDK** | `v0.7.0` | Planned | Spec + `Controls` -> IAS, `Sounds` -> Audio API, `PluginContext` SDK with controlled hooks & `minCoreVersion`, official plugins |
| **Phase 7 — Public V1 Release** | `v1.0.0-rc.1` -> `v1.0.0` | Planned | Frozen public API, remove legacy `packages/achassis`, performance audit, public guides, `.rbxm`/`.rbxl` artifacts |

## Completed in Phase 1 (`v0.2.0`)
- Authored verified specification in `docs/specs/phase1-clean-car.md`.
- Extended pure `packages/physics/src/Units.luau` with RMU (`21.952 kg`), force, torque, spring stiffness, and damping conversion helpers + Lune unit tests.
- Implemented centralized `Tunes`, `VehicleRig`, and `VehicleRegistry` (`CollectionService` `"Vehicle"` + `"TuneId"` + `DescendantAdded` streaming/replication retry) in `packages/core/src/Shared/`.
- Decoupled A-Chassis `Initialize`, `MiscWeld`, and `Units` into `packages/core/src/Server/` (`ChassisInitializer`, `WheelRigBuilder`, `SuspensionBuilder`, `WeldUtils`).
- Decoupled A-Chassis `Drive.luau` into flat DOD micro-modules in `packages/core/src/Client/` (`DriveSession`, `DriveStateInit`, `DriveTypes`, `InputController`, `SteeringController`, `TransmissionController`, `ClutchController`, `EngineController`, `PowertrainController`).
- Built clean zero-script `apps/demo-place/assets/DemoCar.rbxmx` via `scripts/build-demo-car.luau` and verified `.\scripts\check.ps1`, `umbilical test --hidden`, and live Roblox Studio driving (`W/A/S/D`, steering, braking/reverse, zero OpenChassis errors/warnings, visual capture).

## Next Actions
1. Begin Phase 2 (`v0.3.0`): research & author `docs/specs/shapecast-suspension.md` covering SI spring-damper equations, energy-capped impulse damping, and Roblox `Workspace:Spherecast` / `BasePart:ApplyImpulseAtPosition`.
2. Implement pure SI suspension solver in `packages/physics` (`--!strict --!native --!optimize 2`) with 20 / 60 / 240 FPS invariance tests in Lune.
