# OpenChassis Status Dashboard

- **Current Version:** `0.7.0` (Phase 6 — Native IAS, Audio API & PluginContext SDK)
- **Active Phase:** Phase 6 (`v0.7.0`) Completed — Ready for Phase 7 (`Public V1 Release`)
- **Target Next Milestone:** `v1.0.0` (Phase 7 — Public V1 Release)

## Milestone Tracker

| Phase | Target Version | Status | Deliverable |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Umbilical/Luau LSP/Selene/StyLua/Lune/Pesde, CI/Release/Docs workflows, ADRs `0001`–`0004`, research spec template, A-Chassis `v1.7.2-stable` imported |
| **Phase 1 — Clean Car via Umbilical** | `v0.2.0` -> `v0.2.1` | Completed | Verified spec (`phase1-clean-car.md`), `VehicleRegistry` (`CollectionService` `"Vehicle"` + `"TuneId"` + streaming retry), typed `--!strict` `Tune` schema, decoupled server/client runtime, zero-script `DemoCar.rbxmx`, infinite tiled Proving Ground + 5-maneuver Virtual Driver `DriveBench` (`v0.2.1`) |
| **Phase 2 — Basic Shapecast Suspension** | `v0.3.0` | Completed | Verified spec (`shapecast-suspension.md`), pure SI `FixedTimestep` + `Suspension` solver in Lune (20/60/240 FPS), `Spherecast` + `ApplyImpulseAtPosition` + `Motor6D` `PreRender` visual sync, `ContactTractionController`, Proving Ground `SuspensionBumps`/`SuspensionSlope` verified |
| **Phase 3 — Basic Tires, Steering & Powertrain** | `v0.4.0` | Completed | Verified spec (`basic-tires-powertrain.md`), pure SI `Tire` + `Steering` (Ackermann) + `Powertrain` (3-point curve & 6-speed gearbox) in Lune (20/60/240 FPS), `VehicleDriveController` integration, legacy drive controllers removed |
| **Phase 4 — Simcade Physics Depth** | `v0.5.0` -> `v0.5.3` | Completed | Verified specs (`simcade-physics-depth.md`, `collision-stability-auditor.md`), pure SI `PacejkaTire` + `SurfaceMap` + ARB/Camber + `ForcedInduction` + `Assists`, `#CollisionHull` (`OpenChassisHull`/`OpenChassisCharacter` CollisionGroups), 240 Hz `VectorForce` actuators, `castWheel` seam fallback, `DebugOverlay` (`F8`), and 22 `DriveBench` checks (`PhysicsAuditor`) |
| **Phase 5 — Smooth Multiplayer** | `v0.6.0` | Completed | Verified spec (`smooth-multiplayer.md`), 44-byte `SnapshotCodec` (`7.04 Kbps` @ 20 Hz) over `UnreliableRemoteEvent` (`NetworkRelay`), 100 ms `SnapshotBuffer` (`lerp` + `slerp` + 150 ms extrapolation), `PreRender` `BulkMoveTo` `RemoteReplicator`, `CollisionMode`, and 23 `DriveBench` checks (`Phase5MultiplayerCheck`) |
| **Phase 6 — IAS, Audio & Plugin SDK** | `v0.7.0` | Completed | Verified spec (`ias-audio-plugin-sdk.md`), native IAS (`InputContext`/`InputAction`/`InputBinding` via `InputActionRig` + `InputController`), node-based Audio API (`AudioPlayer`/`AudioFader`/`AudioEmitter`/`Wire` via `AudioRig`), typed `PluginContext` SDK (`PluginRegistry` + `PluginHost` + official `EngineAudioPlugin`/`NitrousBoostPlugin`), and 24 `DriveBench` checks (`Phase6SdkCheck`) |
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

## Completed in Hotfixes `v0.5.1` -> `v0.5.3`
- Authored verified specification in `docs/specs/collision-stability-auditor.md` and post-mortem in `docs/learnings/0001-shapecast-collision-and-handover.md`.
- Migrated suspension, tire traction, and aero drag from 60 Hz `ApplyImpulseAtPosition` impulses to continuous 240 Hz `VectorForce` actuators (`SuspensionCornerInit.luau`, `SuspensionRuntime.luau`, `CornerTractionStep.luau`, `VehicleDriveController.luau`), added FPS-invariant `dtCap` damping (`Suspension.luau`, `PacejkaTire.luau`), zero-sum ARB, `MAX_CORNER_LOAD_G = 8.0` bump-stop load cap, and `castWheel` center-`Raycast` fallback on obstacle edges and material seams (`v0.5.3`).
- Switched `#CollisionHull` player isolation from racy `NoCollisionConstraint` creation to permanent `PhysicsService` CollisionGroups (`OpenChassisHull` vs `OpenChassisCharacter`) with non-slippery inelastic properties (`Friction = 0.45`, `Elasticity = 0.0`), zero-lag chassis-local `DebugOverlay` (`F8`), and added `BrakeAndSteer` + expanded `SeatEntryStability` (`22/22` scenarios).

## Completed in Phase 5 (`v0.6.0`)
- Authored verified specification in `docs/specs/smooth-multiplayer.md`.
- Implemented `--!strict --!native --!optimize 2` binary `buffer` codec (`SnapshotCodec.luau`, `44 bytes`, `7.04 Kbps` @ 20 Hz) and fixed-capacity zero-allocation `SnapshotBuffer.luau` (`100 ms` delay, `lerp` + shortest-path `slerp`, capped `150 ms` extrapolation).
- Implemented server `NetworkRelay.luau` (`ReplicatedStorage.OpenChassis.Remotes.VehicleSnapshot` `UnreliableRemoteEvent`, `OpenChassisNetId`, `Server.setCollisionMode`, occupant validation, rate limiting) and client `RemoteReplicator.luau` + `RemoteWheelRig.luau` (`PreRender` `Workspace:BulkMoveTo`, `RemoteVehicleStep` profiler, `CollisionMode = "None" | "KinematicSolid"`).
- Added Lune codec/interpolation/hot-path benchmark tests (`MultiplayerTests.luau`, 27/27 passing, `SnapshotPipeline p95 = 0.00080 ms`) and `Phase5MultiplayerCheck` (23/23 `DriveBench` passing).

## Completed in Phase 6 (`v0.7.0`)
- Authored verified specification in `docs/specs/ias-audio-plugin-sdk.md`.
- Migrated driving controls from raw `UserInputService` key handling to native Roblox IAS (`InputContext`, `InputAction`, `InputBinding`) with runtime rebinding (`InputActionRig.luau` + `InputController.luau`) and chat/TextBox focus gating.
- Implemented node-based 3D Audio API rig (`AudioRig.luau`: `AudioPlayer` -> channel `AudioFader` [`Engine`, `Tires`, `Effects`] -> master `AudioFader` -> `AudioEmitter` via `Wire`, zero legacy `Sound`).
- Implemented typed `PluginContext` SDK (`PluginRegistry.luau`, `PluginHost.luau`, `SDK/init.luau`, `OfficialPlugins/EngineAudioPlugin.luau`, `OfficialPlugins/NitrousBoostPlugin.luau`) with `minCoreVersion` enforcement, LIFO `PluginCleanup`, bounded `PhysicsModifiers`, and `DriveSession` / `VehicleDriveController` integration.
- Added Lune SDK/modifier clamping tests (`SdkTests.luau`, 29/29 passing) and `Phase6SdkCheck` (24/24 `DriveBench` checks).

## Next Actions
1. Begin Phase 7 (`v1.0.0`): freeze public Core/Physics/SDK API surface, remove legacy `packages/achassis`, run full performance/release audit, and ship `.rbxm`/`.rbxl` artifacts.
