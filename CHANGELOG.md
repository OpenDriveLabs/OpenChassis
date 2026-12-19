# Changelog

All notable changes to **OpenChassis** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Releases follow our native multi-channel extended SemVer 2.0 workflow (`canary`, `alpha`, `beta`, `rc`, `stable`) with immutable CI build provenance.

## [1.0.0] - 2026-12-19

### Added
- **Live Next-Gen GTA VI physics runtime orchestration**: wired `NextGenCornerStep.luau`, `NextGenVisualBridge.luau`, and `NextGenPresets.luau` live into `DriveSession.luau`, `VehicleDriveController.luau`, and `Client/init.luau` with zero hot-path allocations, connecting all 13 pure-SI physics modules (`MagicFormula61`, `TireRelaxation`, `SuspensionKinematics`, `TireDeformation`, `TireEnveloping`, `TireThermal`, `TireCatalog`, `TireFeedback`, `Aerodynamics`, `InertiaBallast`, `Differential`, `BrakeThermals`, `SteeringAssist`) plus lazy O(1) `TireDeformRig`/`TireVfxRig` binding and throttled 20 Hz wheel-attachment telemetry attributes.
- **Built-in Next-Gen tune profiles (`Tunes/init.luau`)**: registered `SedanGT`, `SportsGT`, and `OffRoad4x4` alongside `Default` and exposed `Tunes.NextGenPresets` so setting `TuneId = "Default" | "SedanGT" | "SportsGT" | "OffRoad4x4"` works out of the box.
- **Plugin Starter Template (`packages/plugins/starter-template/`)**: added a minimal, forkable `PluginContext` SDK starter project (`example.speed-limiter`, `default.project.json`, `StarterPlugin.luau`, `Install.client.luau`, `README.md`) with 6 dedicated Lune tests (`StarterPluginTests.luau`) and offline build verification in `scripts/check.ps1` ([#62](https://github.com/OpenDriveLabs/OpenChassis/issues/62)).
- **Multiplayer handoff, 30-minute soak & Server Authority ADR**: added `packages/physics/tests/MultiplayerSoakTests.luau` proving 2-client Ignition + Powertrain + `SnapshotCodec` driver handoff parity ([#56](https://github.com/OpenDriveLabs/OpenChassis/issues/56)) and a 30-minute (36,000-tick @ 20 Hz) 4-client soak with 24 handoffs, 5% packet loss, 2% out-of-order spikes, and 30–180 ms latency jitter ([#60](https://github.com/OpenDriveLabs/OpenChassis/issues/60)), plus [ADR-0008](./docs/adr/0008-server-authority-evaluation.md) evaluating Roblox Server Authority and defining the opt-in `v2.x` migration path ([#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54)).
- **Live Next-Gen runtime test suite (`packages/physics/tests/NextGenRuntimeTests.luau`)**: added coupled 13-module launch/aero/brake/corner/flat-tire, L/R MF61 symmetry, reverse MF61 traction, 20/60/120/240 Hz determinism, NaN safety, and 0 KB GC benchmark tests — bringing the unified Lune suite (`run.luau`) to **148 tests, 0 `[XFAIL]`**.

### Fixed
- **20 / 60 / 120 / 240 Hz launch & brake-to-stop invariance ([#66](https://github.com/OpenDriveLabs/OpenChassis/issues/66))**: added deep-slip hyperbolic attenuation in `Assists.luau`, internal `1/120 s` time-averaged substepping and `10/s` exponential torque-cut recovery in `Powertrain.luau`, and upshift RPM sync / brake-transition throttle close in `PowertrainShift.luau`, eliminating all `[XFAIL]` expectations in `VehicleTests.luau` without relaxing any spread threshold.

### Changed
- Promoted OpenChassis to Stable **`1.0.0`** (`packages/core/src/Shared/Version.luau`, `pesde.toml`) and updated `README.md`, `docs/index.md`, `docs/roadmap.md`, and `packages/plugins/README.md`.
- Extracted `DriveStateInit.resetState` to keep `DriveSession.luau` cleanly under the 300-line micro-module limit, and verified all 5 release artifacts + `starter-template` build in `scripts/check.ps1`.

## [0.9.0-beta.1] - 2026-12-19

### Added
- **Plug-and-play release distribution**: added `OpenChassis-Kit.rbxm` (`kit.project.json`, `packages/kit/src/`), clean turnkey `OpenChassis-Demo.rbxl` (`apps/demo-place/release.project.json` with zero internal test harnesses), and deterministic `SHA256SUMS.txt` verification (`scripts/release-assets.ps1`, `scripts/test-release-assets.ps1`).
- **Multi-channel extended SemVer 2.0 release pipeline**: added `scripts/set-version.luau`, extended `Version.luau` (`canary < alpha < beta < rc < stable` + `+b<run>.<sha7>` provenance), `packages/physics/tests/VersionTests.luau`, `.github/workflows/release.yml`, `.github/workflows/canary.yml`, and [docs/architecture/versioning.md](./docs/architecture/versioning.md).
- **Standalone Ignition plugin (`OpenChassis-Ignition.rbxm`)**: added `packages/plugins/ignition` (`IgnitionLogic.luau`, `Ignition.luau`, `Install.client.luau`), Lune suite `packages/physics/tests/IgnitionPluginTests.luau`, and [docs/plugins/ignition.md](./docs/plugins/ignition.md) implementing `Off` / `Accessory` / `Cranking` / `Running` / `Stalled` state transitions, starter cooldown/overheat, battery drain/recharge, and drive-torque gating exclusively through `PluginContext`.
- **13 Next-Gen pure-SI physics modules (`packages/physics/src/`)**: added `MagicFormula61`, `TireRelaxation`, `SuspensionKinematics`, `TireDeformation`, `TireEnveloping`, `TireThermal`, `TireCatalog`, `TireFeedback`, `Aerodynamics`, `InertiaBallast`, `Differential`, `BrakeThermals`, and `SteeringAssist`, exported from `packages/physics/src/init.luau` with 6 dedicated Lune test suites (`MagicFormula61Tests`, `KinematicsDeformTests`, `AeroBallastTests`, `TireEnvThermalTests`, `DrivetrainBrakesTests`, `TireFeedbackTests`).
- **Client visual deformation & feedback rigs (`packages/core/src/Client/`)**: added and exported `TireDeformRig.luau` (38-bone SkinnedMesh LBS contact flattening, sidewall bulge, lateral shear, and tread windup) and `TireVfxRig.luau` (read-only slip-power audio/smoke/skid/spray/rim-spark driver).
- **245/40 R18 deformable SkinnedMesh tire asset**: added TOS-safe 38-bone glTF 2.0 binary (`apps/demo-place/assets/tires/OpenChassis_245_40_R18_Deformable.glb`, 2,496 tris / 1,403 verts), 4× `1024×1024` PBR texture maps (`albedo`, OpenGL Y+ `normal`, `roughness`, `metalness`), deterministic generator (`tools/tire-generator/GenerateDeformableTire.ps1`), and [docs/guides/deformable-tire-asset.md](./docs/guides/deformable-tire-asset.md).
- **Audited English GTA VI vehicle physics research corpus & documentation**: added 59-file English research library + MF 6.1 validation scripts in `docs/research/`, [ADR-0007](./docs/adr/0007-nextgen-gta6-physics-architecture.md), and guides for [installation](./docs/guides/installation.md), [vehicle rigging & tuning](./docs/guides/rigging-and-tuning.md), and the [Plugin SDK](./docs/guides/plugin-sdk.md).
- **Zero-Python verification & Bug Hunter**: added `scripts/bug-hunt.ps1` and `packages/physics/tests/BugHunterTests.luau` for adversarial fuzzing and static pure-physics invariant checks, plus `scripts/check.ps1 -Fast` and `scripts/drivebench.ps1 -Quick`.

### Changed
- Upgraded Umbilical toolchain pin to `0.7.1` in `rokit.toml` and consolidated workspace rules and skills into `.agents/` as the single source of truth.
- Updated `scripts/check.ps1`, CI workflows, and release pipelines to build and SHA-256 verify all 5 release artifacts (`OpenChassis-Kit.rbxm`, `OpenChassis.rbxm`, `OpenChassis-TelemetryDashboard.rbxm`, `OpenChassis-Ignition.rbxm`, `OpenChassis-Demo.rbxl`).

### Removed
- Removed `release-please` configuration (`.release-please-manifest.json`, `release-please-config.json`), Python release scripts (`scripts/release_assets.py`, `scripts/test_release_assets.py`), and duplicate legacy skill/contract mirrors.

## [0.8.0] - 2026-12-09

### Added
- Standalone telemetry dashboard plugin (`packages/plugins/telemetry-dashboard`): shows live speed (km/h), engine RPM and gear from `PluginContext` telemetry, declares `minCoreVersion`, installs and removes through Studio without editing the runtime, and ships as `OpenChassis-TelemetryDashboard.rbxm` next to `OpenChassis.rbxm`. Survives `StarterGui` respawns, validates the core SDK before installing, and refreshes at a frame-rate independent 20 Hz. See `docs/plugins/telemetry-dashboard.md`.
- `scripts/drivebench.ps1 -WithDashboard` runs the full DriveBench with the telemetry dashboard loaded (`apps/demo-place/with-dashboard.project.json`).
- `scripts/drivebench.ps1`: runs all 24 DriveBench scenarios in one call, with quoting that works in Windows PowerShell 5.1.

### Changed
- Rewrote `AGENTS.md` as the single short contract for every agent; `CLAUDE.md` and `.agents/rules` now point to it.
- Merged five agent skills into `spec`, `verify` and `release`, mirrored to `.claude/skills` and checked by `check-docs-sync`.
- Dropped the phase concept: versions only, roadmap in GitHub Milestones, code reaches `main` through squash-merged PRs.

### Fixed
- `scripts/drivebench.ps1` takes a machine-wide lock, so DriveBench runs from parallel worktrees execute one after the other instead of slowing each other down.

### Removed
- Duplicate GitHub labels (`bug`, `enhancement`, `documentation`) and the eight `phase:*` labels; issue templates and release notes now use `fix`, `feat` and `docs`.
- Legacy A-Chassis 1.7.2 baseline (`packages/achassis/`, `A-Chassis.1.7.2.rbxm`) and the one-shot `scripts/build-demo-car.luau` converter; kept at Git tag `achassis-baseline`.
- `docs/STATUS.md` and `docs/roadmap/milestones.md` (duplicated README, CHANGELOG and Milestones).

## [0.7.0] - 2026-12-08

### Added
- Authored Phase 6 specification in `docs/specs/ias-audio-plugin-sdk.md`.
- Implemented native Roblox Input Action System (`InputContext`, `InputAction`, `InputBinding`) rig `packages/core/src/Client/InputActionRig.luau` with runtime rebinding and `InputController.luau` signal integration + chat/TextBox focus gating.
- Implemented node-based Roblox Audio API rig `packages/core/src/Client/AudioRig.luau` (`AudioPlayer` -> channel `AudioFader` [`Engine`, `Tires`, `Effects`] -> master `AudioFader` -> `AudioEmitter` via `Wire`, zero legacy `Sound`).
- Implemented typed `PluginContext` SDK (`packages/core/src/SDK/PluginRegistry.luau`, `PluginHost.luau`, `SDK/init.luau`) with `minCoreVersion` validation, LIFO `PluginCleanup`, NaN/magnitude clamping on `PhysicsModifiers`, scoped `BindableEvent` message bus, and official opt-in plugins (`EngineAudioPlugin`, `NitrousBoostPlugin`).
- Extracted `packages/core/src/Client/SnapshotPublisher.luau` and integrated `AudioRig` + `PluginHost` physics modifiers into `DriveSession.luau`, `VehicleDriveController.luau`, and `CornerTractionStep.luau`.
- Added Lune unit tests in `packages/physics/tests/SdkTests.luau` (29/29 passing) and `Phase6SdkCheck` in `DrivePhaseChecks.luau` / `DriveStaticChecks.luau` (24/24 `DriveBench` scenarios).

### Changed
- Updated `Version.luau`, `pesde.toml`, `README.md`, `docs/STATUS.md`, `docs/index.md`, and `docs/benchmarks/baselines.json` to `0.7.0`.

## [0.6.0] - 2026-12-08

### Added
- Authored Phase 5 specification in `docs/specs/smooth-multiplayer.md`.
- Implemented pure `--!strict --!native --!optimize 2` binary `buffer` wire codec `packages/core/src/Shared/SnapshotCodec.luau` (`44 bytes` per packet, `7.04 Kbps` at `20 Hz`, `matrixToQuat`, `i16` normalized quaternions and velocities, `u8` suspension travel ratios) and fixed-capacity zero-allocation `SnapshotBuffer.luau` (`100 ms` playback buffer, `lerp` + shortest-path `slerp`, `150 ms` max extrapolation).
- Implemented `packages/core/src/Server/NetworkRelay.luau` managing `ReplicatedStorage.OpenChassis.Remotes.VehicleSnapshot` (`UnreliableRemoteEvent`), monotonic `OpenChassisNetId` (`1..65535`) assignment, `Server.setCollisionMode`, occupant authorization, `0.035 s` rate limiting, and timestamp skew clamping before relay.
- Implemented `packages/core/src/Client/RemoteReplicator.luau` interpolating non-local vehicles in `PreRender` (up to `240 Hz`) via `Workspace:BulkMoveTo(..., Enum.BulkMoveMode.FireCFrameChanged)`, driving remote wheel `Motor6D.C0` transforms, enforcing `CollisionMode` (`"None" | "KinematicSolid"`), and profiling under `RemoteVehicleStep`.
- Added 20 Hz snapshot publishing in `DriveSession.luau`, Lune fuzz/interpolation/benchmark tests in `packages/physics/tests/MultiplayerTests.luau`, and `Phase5MultiplayerCheck` in `DrivePhaseChecks.luau` / `DriveStaticChecks.luau` (23/23 `DriveBench` scenarios).

### Changed
- Exported `SnapshotCodec`, `SnapshotBuffer`, `VehicleSnapshot`, and `PlaybackBuffer` from `packages/core/src/init.luau` and integrated `NetworkRelay` / `RemoteReplicator` lifecycles into `Server/init.luau` and `Client/init.luau`.
- Updated `Version.luau`, `pesde.toml`, `README.md`, `docs/STATUS.md`, and `docs/benchmarks/baselines.json` to `0.6.0`.

## [0.5.3] - 2026-12-08

### Added
- Added `BrakeAndSteer` proving-ground maneuver in `apps/demo-place/src/server/DriveManeuvers.luau` and `DriveBench.luau` verifying combined full braking and steering authority (`44+ deg` yaw, `0.000 m/s` vertical settle).
- Added `maxHeightGainM` and `maxVerticalVelMs` tracking in `PhysicsAuditor.luau` with flight/launch regression bounds in `ObstacleCurbCheck` and `ObstacleCoastNoBoost`, plus enter/exit/re-enter + `CollisionGroup` checks in `SeatEntryStability`.
- Added Lune unit tests for engine-braking overspeed momentum cap, suspension hard bottom-out `G`-cap, low-speed kinematic wheel `omega` sync/rest decay, and ESC understeer inside-rear brake selection in `SimcadePhysicsTests.luau`.

### Changed
- Replaced 60 Hz `ApplyImpulseAtPosition` calls with continuous 240 Hz `VectorForce` actuators across `SuspensionCornerInit.luau`, `SuspensionRuntime.luau`, `CornerTractionStep.luau`, `VehicleDriveController.luau`, and `DriveSession.luau`, eliminating vertical rest/cruise jitter and rendering visual wheels before Camera (`Camera - 1`) with direct render-frame `castWheel` sync and zero-lag `safeDt` spin integration.
- Added `castWheel` center-`Raycast` fallback in `SuspensionRuntime.luau` so side-grazing vertical edges or material/part seams never drops wheel ground contact (`grounded = false`), plus `dtCap = math.max(dt, 1 / 60)` FPS-invariant damping across `Suspension.luau`, `PacejkaTire.luau`, and `stepParkedDamping`.
- Preserved grounded rebound tire load in `CornerTractionStep.luau`, added zero-sum ARB clamping and `MAX_CORNER_LOAD_G = 8.0` bump-stop load cap in `SuspensionRuntime.luau` / `Suspension.luau`, softened `BumpStopStiffnessRatio` to `2.5` and suspension to `1.55 / 1.65 Hz` (`DefaultPhysics.luau`), and applied vertical/surface-normal force alignment to stop obstacle launches.
- Fixed `PacejkaTire.luau` low-speed `kOmega` freeze and engine-braking coast momentum cap so visual wheels stop cleanly at rest and match road speed smoothly.
- Tuned smooth non-oscillating ABS modulation (`absBrakeScale`, `absSlipThreshold = 0.14`, `maxBrakeTorqueNm = 5800`), Bosch-style ESC (inside-rear understeer / outside-front oversteer), and speed-progressive steering (`maxSteerDeg = 34`, `steerDecaySpeedMs = 32`, `minSteerRatio = 0.16`).
- Replaced racy enter/exit `NoCollisionConstraint` creation with permanent `PhysicsService` CollisionGroups (`OpenChassisHull` vs `OpenChassisCharacter`), raised `#CollisionHull` clearance (`0.85 * maxWheelRadiusM`), and set non-slippery inelastic hull properties (`Friction = 0.45`, `Elasticity = 0.0`) in `CollisionHullBuilder.luau` and `ChassisInitializer.luau`.
- Switched `DebugOverlay.luau` (`F8`) adornments to chassis-local `weightBrick` space with a hoisted `LINE_DOWN_ROT` transform (zero high-speed lag), removed dead `prevTravelMeters`/`contactPos`/`_alpha` state, deduplicated ESC loops, and optimized hot-path matrix work.

## [0.5.2] - 2026-12-08

### Added
- Added `ObstacleCoastNoBoost` energy-conservation scenario in `apps/demo-place/src/server/DriveStabilityManeuvers.luau` and `DriveBench.luau` verifying coasting over `BumpField` does not inject obstacle speed boosts (`gain <= 2.0 km/h`).
- Added steep-edge rejection (`dotUp = 0.25`) and `45°` attenuation tests in `packages/physics/tests/SuspensionTests.luau`.

### Changed
- Raised `MIN_SURFACE_NORMAL_DOT_UP` to `0.35` and scaled unilateral normal force by `surfaceNormalDotUp` in `packages/physics/src/Suspension.luau`.
- Projected `compressionVelocityMs` along chassis `UpVector`, computed `surfaceNormalDotUp` relative to `up`, and applied suspension impulses strictly along `up` at `mountWorld` in `packages/core/src/Shared/SuspensionRuntime.luau` (eliminating horizontal catapult impulses off bump/curb edges).
- Added tire contact-normal fallback to `chassisUp` when `contactNormal:Dot(chassisUp) < 0.80` in `packages/core/src/Client/CornerTractionStep.luau`.
- Updated `docs/specs/collision-stability-auditor.md`, `docs/learnings/0001-shapecast-collision-and-handover.md`, `docs/benchmarks/baselines.json`, and bumped version to `0.5.2` (`Version.luau`, `pesde.toml`).

## [0.5.1] - 2026-12-08

### Added
- Authored `docs/specs/collision-stability-auditor.md` and `docs/learnings/0001-shapecast-collision-and-handover.md`.
- Added `packages/core/src/Server/CollisionHullBuilder.luau` generating a frictionless `#CollisionHull` above wheel clearance and setting `CanCollide = false` on loose visual `Body`/`Misc` parts.
- Added `packages/core/src/Client/DebugOverlay.luau` (`F8` or `OpenChassisDebug` attribute) visualizing `#CollisionHull`, cast rays, and wheel contact states in 3D.
- Added `apps/demo-place/src/server/PhysicsAuditor.luau`, `DriveStabilityManeuvers.luau`, `ImpactWall`/`WallImpactPad` (`TestTrackBuilder.luau`), and client `WheelAudit` (`DriveBenchBridge.luau`, `VirtualDriverBridge.luau`) verifying `SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, and `ObstacleCurbCheck`.

### Changed
- Extended `Suspension.luau` (`bottomedOut`, energy-capped hard stop impulse, `0.015 m/s` damper deadband) and increased `CastStartMarginMeters` to `0.55` in `DefaultPhysics.luau`.
- Updated `ChassisInitializer.luau` (`NoCollisionConstraint` + `Massless` character safety on `SeatWeld`/`Occupant` and parked velocity zeroing), `Client/init.luau` (synchronous `DriveSession` attach when initialized), `DriveSession.luau` (`BindToRenderStep(Character)`, `0.25 s` entry rest grace damping), and `SuspensionRuntime.luau` (`syncInitial`, `PreRender` smoothing, and render-frame ground clamp).
- Bumped package and runtime version to `0.5.1` (`Version.luau`, `pesde.toml`).

## [0.5.0] - 2026-12-08

### Added
- Authored verified Phase 4 research specification in `docs/specs/simcade-physics-depth.md`.
- Implemented pure SI `SurfaceMap` (`packages/physics/src/SurfaceMap.luau`), `PacejkaTire` (`packages/physics/src/PacejkaTire.luau`), `ForcedInduction` (`packages/physics/src/ForcedInduction.luau`), `PowertrainShift` (`packages/physics/src/PowertrainShift.luau`), and `Assists` (`packages/physics/src/Assists.luau`) modules (`--!strict --!native --!optimize 2`) exported via `packages/physics/src/init.luau`.
- Extended `Suspension.luau` with `computeArbForceN` and `computeDynamicCamberRad`, and extended `PowertrainTypes.luau` / `Powertrain.luau` with `DCT` shifting, forced induction boost, Launch Control RPM hold, and external `torqueMultiplier`.
- Added Lune unit, 20 / 60 / 240 FPS Simcade invariance, and 5,000-iteration hot-path benchmark tests (`packages/physics/tests/SimcadePhysicsTests.luau`).
- Extracted `SuspensionCornerInit.luau` and `CornerTractionStep.luau` to keep all micro-modules `<= 300 lines`, and added `Simcade` tune defaults (`PhysicsTuneTypes.luau`, `Tunes/DefaultPhysics.luau`, `Tunes/Default.luau`).
- Added `DryStripPad`/`IceStripPad` (`TestTrackBuilder.luau`), `DrivePhaseChecks.luau` (`Phase4SimcadeCheck`), and `SurfaceGripComparison` maneuver (`DriveManeuvers.luau`, `DriveBench.luau`).

### Changed
- Upgraded `SuspensionRuntime.luau` with front/rear Anti-Roll Bar load transfer, `Wetness` attribute sampling, and dynamic camber (`Motor6D.C0`), and upgraded `VehicleDriveController.luau`, `DriveTypes.luau`, `DriveStateInit.luau`, and `DriveSession.luau` to integrate real wheel `ω`, Pacejka tires, Turbo boost, and ABS/TCS/ESC/Launch Control.
- Bumped package and runtime version to `0.5.0` (`packages/core/src/Shared/Version.luau`, `pesde.toml`), closing Phase 4.

## [0.4.0] - 2026-12-08

### Added
- Authored verified Phase 3 research specification in `docs/specs/basic-tires-powertrain.md`.
- Implemented pure SI `Tire` (`packages/physics/src/Tire.luau`), `Steering` (`packages/physics/src/Steering.luau`), `PowertrainTypes` (`packages/physics/src/PowertrainTypes.luau`), and `Powertrain` (`packages/physics/src/Powertrain.luau`) modules (`--!strict --!native --!optimize 2`) exported via `packages/physics/src/init.luau`.
- Added Lune unit, 15° slope hill-hold, 20 FPS energy-capped braking, Ackermann geometry, 20 / 60 / 240 FPS invariance, and hot-path benchmark tests (`packages/physics/tests/TirePowertrainTests.luau`).
- Extracted `packages/core/src/Shared/PhysicsTuneTypes.luau` and `packages/core/src/Shared/Tunes/DefaultPhysics.luau` with calibrated `BasicTire`, `BasicSteering`, and `BasicPowertrain` SI defaults.
- Implemented `packages/core/src/Client/VehicleDriveController.luau` integrating `SuspensionRuntime`, `Steering`, `Powertrain`, and `Tire`, and added `Phase3TirePowertrainCheck` in `apps/demo-place/src/server/DriveStaticChecks.luau`.

### Changed
- Refactored `DriveTypes.luau`, `DriveStateInit.luau`, `DriveSession.luau`, `TuneTypes.luau`, and `Tunes/Default.luau` to drive through `VehicleDriveController` and `PowertrainState`.
- Removed interim and legacy client drive modules (`ContactTractionController.luau`, `EngineController.luau`, `ClutchController.luau`, `TransmissionController.luau`, `SteeringController.luau`).
- Bumped package and runtime version to `0.4.0` (`packages/core/src/Shared/Version.luau`, `pesde.toml`), closing Phase 3.

## [0.3.0] - 2026-12-08

### Added
- Authored verified Phase 2 research specification in `docs/specs/shapecast-suspension.md`.
- Implemented pure SI `FixedTimestep` accumulator (`packages/physics/src/FixedTimestep.luau`) and mass-invariant quarter-car `Suspension` solver (`packages/physics/src/Suspension.luau`) with progressive soft bump stops and analytically energy-capped exponential damping (`--!strict --!native --!optimize 2`).
- Added Lune unit, 20 FPS stutter energy-cap, 20 / 60 / 240 FPS drop-and-settle invariance, and hot-path benchmark tests (`packages/physics/tests/SuspensionTests.luau`).
- Extended `TuneTypes` and `Tunes.Default` with `ShapecastSuspension` parameters (`FrontFrequencyHz`, `RearFrequencyHz`, `FrontDampingBump`/`Rebound`, `RearDampingBump`/`Rebound`, rest lengths, bump stops, cast margin, visual grip).
- Implemented shared `packages/core/src/Shared/SuspensionRuntime.luau` (`Workspace:Spherecast` + `ApplyImpulseAtPosition` + `PreRender` `Motor6D` visual wheel interpolation + parked damping).
- Implemented client `packages/core/src/Client/ContactTractionController.luau` bridging `EngineController`/`TransmissionController`/`SteeringController` to Shapecast normal loads.
- Added `Phase2ShapecastCheck`, `SuspensionBumps`, and `SuspensionSlope` scenarios in `apps/demo-place/src/server/` (`DriveStaticChecks.luau`, `DriveBench.luau`, `DriveManeuvers.luau`).

### Changed
- Refactored `WheelRigBuilder.luau` and `ChassisInitializer.luau` to replace legacy `SpringConstraint`/`HingeConstraint` physical wheels with massless, non-collidable `Motor6D` (`WheelVisualMotor`) visual wheels and server-owned idle suspension (`Server/init.luau`).
- Refactored `DriveSession.luau`, `DriveStateInit.luau`, `DriveTypes.luau`, and `SteeringController.luau` to step via `FixedTimestep` + `SuspensionRuntime` + `PreRender` visual sync.
- Removed obsolete `packages/core/src/Server/SuspensionBuilder.luau` and `packages/core/src/Client/PowertrainController.luau`.
- Bumped package and runtime version to `0.3.0` (`packages/core/src/Shared/Version.luau`, `pesde.toml`), closing Phase 2.

## [0.2.1] - 2026-12-08

### Added
- Added `apps/demo-place/src/server/InfiniteGround.luau`: 3x3 tiled infinite `Asphalt` floor (`400 m` tiles under Roblox's `2048 stud` `Part` limit) that recenters dynamically around `DemoCar` and removes conflicting default `Baseplate`.
- Added `VirtualInput` override & `resetState()` hooks in `packages/core/src/Client/` (`DriveTypes.luau`, `DriveSession.luau`, `Client/init.luau`) and `apps/demo-place/src/client/DriveBenchBridge.luau` for deterministic automated driving tests.
- Added `apps/demo-place/src/server/TelemetryRecorder.luau` and `DriveManeuvers.luau` executing 5 real physical proving-ground maneuvers (`RestStability`, `StraightAcceleration`, `StepSteerLeftRight`, `BrakeAndReverse`, `SuspensionDrop`) inside a single headless `umbilical test --hidden` pass.
- Recorded measured `v0.2.1` maneuver telemetry and profiler baselines in `docs/benchmarks/baselines.json`.

### Changed
- Refactored `apps/demo-place/src/server/TestTrackBuilder.luau` to split `MainStraight` into two `500 m` segments (`< 2048 studs`), elevate track decks (`+0.02 m`) to eliminate Z-fighting, and spawn `DemoCar` cleanly on `DefaultPad`.
- Updated `AGENTS.md`, `.agents/rules/openchassis-engineering.md`, and `.agents/skills/studio-playtest-mcp/SKILL.md` to standardize on the **Umbilical-first** automated proving-ground test flow (reserving Studio MCP for milestone visual captures).
- Bumped patch version to `0.2.1` (`packages/core/src/Shared/Version.luau`, `pesde.toml`).

## [0.2.0] - 2026-12-08

### Added
- Authored verified Phase 1 research specification in `docs/specs/phase1-clean-car.md`.
- Extended `packages/physics/src/Units.luau` with `KG_PER_RMU`, `RMU_PER_KG`, `GRAVITY_EARTH_MS2`, `LBFT_TO_NM`, Roblox force/torque/stiffness/damping conversions, and matching Lune unit tests.
- Implemented typed `--!strict` vehicle tune schema and registry (`packages/core/src/Shared/TuneTypes.luau`, `Tunes/Default.luau`, `Tunes/init.luau`).
- Implemented `packages/core/src/Shared/VehicleRig.luau` and `VehicleRegistry.luau` (`CollectionService` `"Vehicle"` tag, `"TuneId"` attribute validation, deterministic cleanup, and `DescendantAdded` streaming/replication retry).
- Implemented decoupled server chassis initialization (`packages/core/src/Server/`: `WeldUtils.luau`, `SuspensionBuilder.luau`, `WheelRigBuilder.luau`, `ChassisInitializer.luau`, `Server/init.luau`).
- Implemented decoupled DOD client driving runtime (`packages/core/src/Client/`: `DriveTypes.luau`, `DriveStateInit.luau`, `InputController.luau`, `SteeringController.luau`, `TransmissionController.luau`, `ClutchController.luau`, `EngineController.luau`, `PowertrainController.luau`, `DriveSession.luau`, `Client/init.luau`).
- Added `scripts/build-demo-car.luau` to strip all scripts and RobloxScript-only `SourceAssetId` from `A-Chassis.1.7.2.rbxm` into zero-script `apps/demo-place/assets/DemoCar.rbxmx`.
- Added `Phase1CleanCarCheck` scenario to `apps/demo-place/src/server/DriveBench.luau` and zero-script checks to `apps/demo-place/tests/edit_check.luau`.

### Changed
- Mounted `DemoCar.rbxmx` in `apps/demo-place/default.project.json` under `Workspace.Vehicles.DemoCar` (replacing inline-scripted `A-Chassis-1.7.2`).
- Promoted package and runtime version from `0.2.0-alpha.1` to `0.2.0` (`packages/core/src/Shared/Version.luau`, `pesde.toml`), closing Phase 1.

## [0.2.0-alpha.1] - 2026-12-08

### Added
- Documented **Clean Layered + Data-Oriented Design (DOD) + Single-Entrypoint Micro-Modules** architecture (`<= 300 lines/module`, zero metatables in hot paths) in `docs/adr/0005-clean-layered-dod-architecture.md`.
- Added `packages/core/src/Shared/Profiler.luau` (`debug.profilebegin`/`end` MicroProfiler integration, `os.clock()` `p50`/`p95`/`p99` histograms, non-deprecated `Stats` + `gcinfo()` snapshots, and hard performance budgets).
- Added layered `packages/core/src/` structure (`Shared/`, `Server/`, `Client/`, `SDK/`).
- Added Lune multi-FPS, deterministic seeded fuzzing, and hot-path GC/timing harness (`packages/physics/tests/Harness.luau`).
- Added procedural SI `TestTrackBuilder` (1,000 m straight, 15°/30° slopes, 5/10/20 cm bumps, 50 m skidpad, multi-material strips, named spawn pads), `DriveBench`, and single-entrypoint `Bootstrap.server.luau` / `Bootstrap.client.luau` in `apps/demo-place/`.
- Added Obsidian Docs-as-Vault structure (`docs/benchmarks/`, `docs/learnings/`, `.obsidian/` ignored in `.gitignore`) and `docs/specs/test-and-perf-foundation.md`.

### Changed
- Bumped pre-release version to `0.2.0-alpha.1` (`packages/core/src/Shared/Version.luau`, `pesde.toml`).
- Updated `scripts/check.ps1`, `.github/workflows/ci.yml`, and `.github/workflows/release.yml` to check `apps/demo-place/src` and `apps/demo-place/tests`.
- Moved `A-Chassis-1.7.2` under `Workspace/Vehicles/A-Chassis-1.7.2` in `apps/demo-place/default.project.json`.

## [0.1.0] - 2026-12-08

### Added
- Imported official A-Chassis `v1.7.2-stable` (`lisphm/A-Chassis`, MPL-2.0) Car scripts under `packages/achassis/Scripts/` and `A-Chassis.1.7.2.rbxm` under `apps/demo-place/assets/`.
- Mounted `A-Chassis-1.7.2` directly in `apps/demo-place/default.project.json` for Rojo syncing.

### Changed
- Revised ADR-0001, `docs/roadmap/milestones.md`, `docs/STATUS.md`, `README.md`, `CONTRIBUTING.md`, and `AGENTS.md` to rewrite OpenChassis incrementally on top of the A-Chassis 1.7.2 living baseline across a 7-phase SemVer-per-Phase roadmap (`v0.1.0` through `v0.6.0` -> `v1.0.0`).
- Scoped `.github/workflows/release.yml` formatting, linting, and sourcemap steps to `packages/physics`, `packages/core`, and `default.project.json`, matching CI.
- Promoted package and runtime version from `0.1.0-alpha.1` to `0.1.0` (`Version.luau`, `pesde.toml`), closing Phase 0.

## [0.1.0-alpha.1] - 2026-12-07

### Added
- Initialized `OpenDriveLabs/OpenChassis` monorepo layout (`packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Added toolchain configurations (`rokit.toml`, `pesde.toml`, `.luaurc`, `stylua.toml`, `selene.toml`, `default.project.json`).
- Added governance and automation (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `scripts/check.ps1`, GitHub Actions CI/Release/Docs workflows, Issue Forms, PR template, Dependabot).
- Added Docs-as-Vault (`docs/`) with roadmap (`v0.1.0` -> `v1.0.0`), live status board, units specification, and ADRs `0001` through `0004`.
- Added `.agents/` engineering rules and 3 custom skills (`luau-quality-gate`, `studio-playtest-mcp`, `vehicle-physics-spec`).
- Added core `Version.luau` single-source-of-truth module and pure `Units.luau` SI <-> Studs conversion module with Lune smoke tests.
