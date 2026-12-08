# OpenChassis Status Dashboard

- **Current Version:** `0.4.0` (Phase 3 — Basic Tires, Steering & Powertrain)
- **Active Phase:** Phase 3 Completed — Ready for Phase 4 (`Simcade Physics Depth`)
- **Target Next Milestone:** `v0.5.0` (Phase 4 — Simcade Physics Depth)

## Milestone Tracker

| Phase | Target Version | Status | Deliverable |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Umbilical/Luau LSP/Selene/StyLua/Lune/Pesde, CI/Release/Docs workflows, ADRs `0001`–`0004`, research spec template, A-Chassis `v1.7.2-stable` imported |
| **Phase 1 — Clean Car via Umbilical** | `v0.2.0` -> `v0.2.1` | Completed | Verified spec (`phase1-clean-car.md`), `VehicleRegistry` (`CollectionService` `"Vehicle"` + `"TuneId"` + streaming retry), typed `--!strict` `Tune` schema, decoupled server/client runtime, zero-script `DemoCar.rbxmx`, infinite tiled Proving Ground + 5-maneuver Virtual Driver `DriveBench` (`v0.2.1`) |
| **Phase 2 — Basic Shapecast Suspension** | `v0.3.0` | Completed | Verified spec (`shapecast-suspension.md`), pure SI `FixedTimestep` + `Suspension` solver in Lune (20/60/240 FPS), `Spherecast` + `ApplyImpulseAtPosition` + `Motor6D` `PreRender` visual sync, `ContactTractionController`, Proving Ground `SuspensionBumps`/`SuspensionSlope` verified |
| **Phase 3 — Basic Tires, Steering & Powertrain** | `v0.4.0` | Completed | Verified spec (`basic-tires-powertrain.md`), pure SI `Tire` + `Steering` (Ackermann) + `Powertrain` (3-point curve & 6-speed gearbox) in Lune (20/60/240 FPS), `VehicleDriveController` integration, legacy drive controllers removed |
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

## Completed in Phase 2 (`v0.3.0`)
- Authored verified specification in `docs/specs/shapecast-suspension.md`.
- Implemented pure SI `FixedTimestep` accumulator and mass-invariant quarter-car `Suspension` solver (`--!strict --!native --!optimize 2`) with progressive bump stops and analytically energy-capped exponential damping in `packages/physics/src/`.
- Added Lune unit, 20 / 60 / 240 FPS drop-and-settle invariance, and hot-path benchmark tests in `packages/physics/tests/SuspensionTests.luau`.
- Replaced legacy wheel constraints (`#SA`, `#SB`, `SpringConstraint`, `#AV`, `#BV`) in `WheelRigBuilder` with massless, non-collidable `Motor6D` (`WheelVisualMotor`) visual wheels and shared `SuspensionRuntime` (`Workspace:Spherecast` + `ApplyImpulseAtPosition` + `PreRender` interpolation).
- Added server idle suspension (`Server/init.luau`) and client `ContactTractionController` + `DriveSession` integration, verified across all 12 DriveBench Proving Ground checks including `SuspensionBumps` and `SuspensionSlope`.

## Completed in Phase 3 (`v0.4.0`)
- Authored verified specification in `docs/specs/basic-tires-powertrain.md`.
- Implemented pure SI `Tire`, `Steering` (Ackermann geometry + speed decay), `PowertrainTypes`, and `Powertrain` (piecewise quadratic 3-point torque curve, 6-speed + reverse gearbox, D<->R at rest, rev limiter, exponential RPM response, aero drag) in `packages/physics/src/` (`--!strict --!native --!optimize 2`).
- Added Lune unit, 20 / 60 / 240 FPS longitudinal & steering invariance, 15° slope hill-hold, and 5,000-iteration hot-path benchmark tests (`packages/physics/tests/TirePowertrainTests.luau`).
- Extracted `PhysicsTuneTypes.luau` and `Tunes/DefaultPhysics.luau` and implemented `packages/core/src/Client/VehicleDriveController.luau`, removing legacy `ContactTractionController`, `EngineController`, `ClutchController`, `TransmissionController`, and `SteeringController`.
- Added `Phase3TirePowertrainCheck` and verified all 13 `DriveBench` Proving Ground checks in headless Studio (`RestStability`, `StraightAcceleration`, `StepSteerLeftRight`, `BrakeAndReverse`, `SuspensionDrop`, `SuspensionBumps`, `SuspensionSlope`).

## Next Actions
1. Begin Phase 4 (`v0.5.0`): research & author `docs/specs/simcade-physics-depth.md` covering Simplified Pacejka (`B, C, D, E`), Combined Slip (Kamm ellipse), Load Sensitivity, wheel rotational inertia (`ω`), ARB, dynamic Camber, Turbo/Supercharger, `SurfaceMap`, and ABS/TCS/ESC.
2. Extend `packages/physics` and `VehicleDriveController` with wheel `ω` integration, multi-surface grip, and stability assists.
