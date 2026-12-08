# Versioned Roadmap & Milestones

OpenChassis follows **SemVer 2.0.0 per Phase** (`MAJOR.MINOR.PATCH[-prerelease]`) with strict, focused micro-phase gates:
- **`v0.X.0`** closes a phase milestone (one small, independently verifiable deliverable per version).
- **`v0.X.0-alpha.N` / `beta.N` / `rc.N`** are used for incremental pre-releases inside an active phase.
- **`v0.X.Y`** is reserved for patch/hotfix releases on top of a completed phase.

Every phase requires:
1. A verified research specification in `docs/specs/<module>.md` before writing code (no coding formulas or APIs from memory).
2. Passing `.\scripts\check.ps1` (`stylua`, `selene`, `umbilical sourcemap`, `luau-lsp`, `lune`).
3. Syncing via **Umbilical** (`umbilical serve` auto-reconnect) and actually driving the car in **Roblox Studio Play mode** (zero errors, real telemetry, visual capture).

OpenChassis uses the official **A-Chassis 1.7.2 (`lisphm/A-Chassis`, `v1.7.2-stable`, MPL-2.0)** car kit as its living Umbilical baseline and rewrites it module-by-module toward the target architecture (without preserving legacy A-Chassis compatibility).

## `v0.1.0` — Phase 0: Foundation & A-Chassis 1.7.2 Baseline
**Definition of Done:**
- Monorepo layout (`packages/achassis`, `packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Rokit toolchain pinned (`umbilical`, `luau-lsp`, `selene`, `stylua`, `lune`, `pesde`).
- CI, Release (`.rbxm`/`.rbxl`), and Docs (GitHub Pages) workflows configured.
- Governance files (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE` MPL-2.0), research spec template (`docs/specs/0000-template.md`), and ADRs `0001`–`0004`.
- `Version.luau` and `Units.luau` passing initial Lune smoke tests.
- Official A-Chassis 1.7.2 (`A-Chassis.1.7.2.rbxm` + `Scripts/`) imported and mounted in `apps/demo-place/default.project.json`.

## `v0.2.0` — Phase 1: Clean Car via Umbilical (`CollectionService` + `TuneId`)
**Definition of Done:**
- Spec authored in `docs/specs/` covering A-Chassis 1.7.2 rig/scripts analysis and `VehicleRegistry` contract.
- Extract scripts out of the A-Chassis 1.7.2 car `Model` into centralized `packages/core` services (`--!strict`).
- Discover vehicles via `CollectionService` tag `"Vehicle"` and `"TuneId"` attribute (zero scripts inside car models).
- Migrate A-Chassis `Initialize`, `MiscWeld`, `Units`, `Tune`, and `Drive` orchestration into `packages/core` and verify the car drives cleanly in Studio via Umbilical.

## `v0.3.0` — Phase 2: Basic Shapecast Suspension
**Definition of Done:**
- Spec authored in `docs/specs/` with verified SI spring-damper equations, energy-capped impulse math, and Roblox `Spherecast` / `ApplyImpulseAtPosition` behavior.
- Minimal pure SI suspension module in `packages/physics` (`--!strict --!native --!optimize 2`) with `FixedTimestep` accumulator verified in Lune at **20, 60, and 240 FPS** (drop & settle test).
- `Shapecast` + `ApplyImpulseAtPosition` suspension + `PreRender` visual wheel sync running on the demo car and verified driving over bumps/slopes in Studio via Umbilical.

## `v0.4.0` — Phase 3: Basic Tires, Steering & Powertrain
**Definition of Done:**
- Spec authored in `docs/specs/` for basic longitudinal/lateral tire force, steering geometry, braking, and simple engine/gearbox curve.
- Minimal pure SI tire/steering/powertrain loop in `packages/physics` tested in Lune (acceleration, braking, rest stability at 0 km/h).
- Replace the remaining A-Chassis drive constraint loop in `packages/core` so the car accelerates, steers, brakes, and reverses cleanly in Studio via Umbilical.

## `v0.5.0` — Phase 4: Simcade Physics Depth (Pacejka, Assists & Tuning)
**Definition of Done:**
- Spec authored in `docs/specs/` for Simplified Pacejka (`B, C, D, E`), Combined Slip (Kamm ellipse), Load Sensitivity, wheel rotational inertia (`ω`), Bump/Rebound asymmetry, ARB, dynamic Camber/Ackermann, M/A/DCT + Turbo, `Enum.Material` + `Wetness` `SurfaceMap`, and ABS/TCS/ESC/Launch Control.
- Full multi-FPS invariance suite (20 / 60 / 240 FPS) passing in Lune.
- Full driving validation in Studio via Umbilical across dry/wet surfaces and corners.

## `v0.6.0` — Phase 5: Smooth Multiplayer Replication
**Definition of Done:**
- Spec authored in `docs/specs/` for 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshot format using `workspace:GetServerTimeNow()`.
- ~100 ms playback buffer with `lerp`/`slerp` interpolation + velocity extrapolation on packet loss in `PreRender` via `workspace:BulkMoveTo`.
- Configurable `CollisionMode = "None" | "KinematicSolid"` for remote vehicles, verified in Studio multi-client / Playtest.

## `v0.7.0` — Phase 6: Native IAS, Audio API & Plugin SDK
**Definition of Done:**
- Spec authored in `docs/specs/` for Roblox **Input Action System (IAS)**, **Audio API**, and `PluginContext` contract.
- Migrate `Controls` -> IAS (`InputContext`, `InputAction`, `InputBinding`), `Sounds` -> Audio API (`AudioPlayer`, `AudioEmitter`, `Wire`).
- Typed `PluginContext` SDK with controlled physics hooks (`torqueMultiplier`, `brakeBias`, `rideHeightOffset`, `extraForce`), `minCoreVersion` validation, deterministic cleanup, and official plugins (`Gauges`, `Sounds`, `Ignition`, `GForces`, `Aerodynamics`) verified driving in Studio.

## `v1.0.0-rc.1` -> `v1.0.0` — Phase 7: Public V1 Release
**Definition of Done:**
- Frozen public `Tune`, `PluginContext`, and rig contracts (removing legacy `packages/achassis` reference scripts).
- Full performance profiling, multi-client soak testing, and final Studio drive verification.
- Complete public documentation (rigging guide, tuning guide, plugin authoring guide).
- Tagged GitHub Release with `OpenChassis.rbxm` and `OpenChassis-Demo.rbxl`.

## `v1.1.0+` — Post-V1 Modular Expansions
- Tire temperature & wear module.
- Solid axle & 6x6+ vehicle layouts.
- Active suspension / Air Ride drive modes.
- Optional `Server Authority` + `ImprovedPhysicsReplication` network adapter.
