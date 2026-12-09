# OpenChassis Status Dashboard

- **Current Version:** `0.5.3` (Phase 4 — Simcade Physics Depth + Collision/Stability Hotfixes)
- **Active Phase:** Phase 4 (`v0.5.3`) Completed — Ready for Phase 5 (`Smooth Multiplayer Replication`)
- **Target Next Milestone:** `v0.6.0` (Phase 5 — Smooth Multiplayer)

## Milestone Tracker

| Phase | Target Version | Status | Deliverable |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Umbilical/Luau LSP/Selene/StyLua/Lune/Pesde, CI/Release/Docs workflows, ADRs `0001`–`0004`, research spec template, A-Chassis `v1.7.2-stable` imported |
| **Phase 1 — Clean Car via Umbilical** | `v0.2.0` -> `v0.2.1` | Completed | Verified spec (`phase1-clean-car.md`), `VehicleRegistry` (`CollectionService` `"Vehicle"` + `"TuneId"` + streaming retry), typed `--!strict` `Tune` schema, decoupled server/client runtime, zero-script `DemoCar.rbxmx`, infinite tiled Proving Ground + 5-maneuver Virtual Driver `DriveBench` (`v0.2.1`) |
| **Phase 2 — Basic Shapecast Suspension** | `v0.3.0` | Completed | Verified spec (`shapecast-suspension.md`), pure SI `FixedTimestep` + `Suspension` solver in Lune (20/60/240 FPS), `Spherecast` + `ApplyImpulseAtPosition` + `Motor6D` `PreRender` visual sync, `ContactTractionController`, Proving Ground `SuspensionBumps`/`SuspensionSlope` verified |
| **Phase 3 — Basic Tires, Steering & Powertrain** | `v0.4.0` | Completed | Verified spec (`basic-tires-powertrain.md`), pure SI `Tire` + `Steering` (Ackermann) + `Powertrain` (3-point curve & 6-speed gearbox) in Lune (20/60/240 FPS), `VehicleDriveController` integration, legacy drive controllers removed |
| **Phase 4 — Simcade Physics Depth** | `v0.5.0` -> `v0.5.3` | Completed | Verified specs (`simcade-physics-depth.md`, `collision-stability-auditor.md`), pure SI `PacejkaTire` + `SurfaceMap` + ARB/Camber + `ForcedInduction` + `Assists`, `#CollisionHull` (`OpenChassisHull`/`OpenChassisCharacter` CollisionGroups), 240 Hz `VectorForce` actuators, `castWheel` seam fallback, `DebugOverlay` (`F8`), and 22 `DriveBench` checks (`PhysicsAuditor`) |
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

## Completed in Phase 4 (`v0.5.0`)
- Authored verified specification in `docs/specs/simcade-physics-depth.md`.
- Implemented pure SI `SurfaceMap`, `PacejkaTire` (Magic Formula `B, C, D, E`, Kamm combined slip, nonlinear load sensitivity, dynamic camber, semi-implicit wheel `ω`), `ForcedInduction` (Turbo spool + Supercharger), `PowertrainShift` (`Auto` / `DCT` / `Manual` + Launch Control), and `Assists` (ABS/TCS/ESC/Launch) plus `Suspension` ARB and dynamic camber (`--!strict --!native --!optimize 2`).
- Added Lune unit, 20 / 60 / 240 FPS Simcade 4-corner invariance, and 5,000-iteration hot-path benchmark tests (`packages/physics/tests/SimcadePhysicsTests.luau`, 24/24 passing).
- Integrated `Simcade` tune schema (`PhysicsTuneTypes.luau`, `Tunes/DefaultPhysics.luau`, `Tunes/Default.luau`), `SuspensionCornerInit.luau`, `SuspensionRuntime.luau` (ARB + `Wetness` attribute + visual camber), `CornerTractionStep.luau`, and `VehicleDriveController.luau`.
- Added `Phase4SimcadeCheck` and `SurfaceGripComparison` (`DryStripPad` vs `IceStripPad`) and verified all 15 `DriveBench` Proving Ground checks in headless Studio (`RestStability`, `StraightAcceleration`, `StepSteerLeftRight`, `BrakeAndReverse`, `SuspensionDrop`, `SuspensionBumps`, `SuspensionSlope`, `SurfaceGripComparison`).

## Completed in Hotfixes `v0.5.1` -> `v0.5.2`
- Authored verified specification in `docs/specs/collision-stability-auditor.md` and post-mortem in `docs/learnings/0001-shapecast-collision-and-handover.md`.
- Implemented frictionless `#CollisionHull` (`CollisionHullBuilder.luau`), `CanCollide = false` on loose visual `Body`/`Misc` parts, elevated `CastStartMarginMeters = 0.55`, and `Suspension.luau` `bottomedOut` + energy-capped hard stop + `0.015 m/s` damper deadband + `MIN_SURFACE_NORMAL_DOT_UP = 0.35`.
- Fixed obstacle edge-normal catapult/boost (`v0.5.2`): `SuspensionRuntime.step` now projects `compressionVelocityMs` and applies spring/damper impulses strictly along chassis `UpVector` at `mountWorld`, and `CornerTractionStep.luau` falls back to `chassisUp` when `contactNormal:Dot(chassisUp) < 0.80`.
- Eliminated seat-entry impulse via `NoCollisionConstraint` + `Massless` character safety during `SeatWeld`/`Occupant`, synchronous `DriveSession` attach (`Client/init.luau`), `SuspensionRuntime.syncInitial`, and `0.25 s` entry rest grace damping (`DriveSession.luau`).
- Eliminated wheel visual jitter and ground clipping via `BindToRenderStep(Character)`, `PreRender` travel smoothing, and render-frame `Spherecast` ground clamping (`SuspensionRuntime.luau`), plus `F8`-toggled 3D `DebugOverlay.luau`.
- Added 60 Hz `PhysicsAuditor.luau` + client `WheelAudit` (`DriveBenchBridge.luau`) and verified all 21 `DriveBench` scenarios (`SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`, `ObstacleCoastNoBoost`).

## Next Actions
1. Begin Phase 5 (`v0.6.0`): research & author `docs/specs/snapshot-replication.md` covering 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots (`workspace:GetServerTimeNow()`), 100 ms playback buffer, `PreRender` `BulkMoveTo` interpolation, and `CollisionMode`.
2. Implement `packages/core` network codecs and remote vehicle interpolator.
