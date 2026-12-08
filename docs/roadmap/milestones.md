# Versioned Roadmap & Milestones

OpenChassis follows **SemVer 2.0.0 per Phase** (`MAJOR.MINOR.PATCH[-prerelease]`) with strict phase gates:
- **`v0.X.0`** closes a phase milestone once all automated checks (`stylua`, `selene`, `luau-lsp analyze`, `lune` tests) and Studio MCP validations pass.
- **`v0.X.0-alpha.N` / `beta.N` / `rc.N`** are used for incremental pre-releases inside an active phase.
- **`v0.X.Y`** is reserved for patch/hotfix releases on top of a completed phase.

OpenChassis uses the official **A-Chassis 1.7.2 (`lisphm/A-Chassis`, `v1.7.2-stable`, MPL-2.0)** car kit as its living Rojo baseline and rewrites it module-by-module toward the target architecture (without preserving legacy A-Chassis compatibility).

## `v0.1.0` — Phase 0: Foundation & A-Chassis 1.7.2 Rojo Baseline
**Definition of Done:**
- Monorepo layout (`packages/achassis`, `packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Rokit toolchain pinned (`rojo`, `luau-lsp`, `selene`, `stylua`, `lune`, `pesde`).
- CI, Release (`.rbxm`/`.rbxl`), and Docs (GitHub Pages) workflows configured.
- Governance files (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE` MPL-2.0).
- Docs-as-Vault with ADRs `0001`–`0004` and 3 custom `.agents/skills/`.
- `Version.luau` and `Units.luau` passing initial Lune smoke tests.
- Official A-Chassis 1.7.2 (`A-Chassis.1.7.2.rbxm` + `Scripts/`) imported and mounted in `apps/demo-place/default.project.json` for Rojo sync.

## `v0.2.0` — Phase 1: Decoupling & Strict Luau (`CollectionService` + `TuneId`)
**Definition of Done:**
- Extract scripts out of the A-Chassis 1.7.2 car `Model` into centralized `packages/core` services (`--!strict`).
- Discover vehicles via `CollectionService` tag `"Vehicle"` and centralized `"TuneId"` attributes (zero scripts inside car models).
- Migrate A-Chassis `Initialize`, `MiscWeld`, `Units`, `Tune`, and `Drive` orchestration into typed `packages/core` modules while keeping the vehicle drivable via Rojo in Studio.

## `v0.3.0` — Phase 2: Pure Physics Core in SI (`packages/physics` + Lune)
**Definition of Done:**
- Pure SI `packages/physics` core (`--!strict --!native --!optimize 2`, zero Roblox `Instance` dependencies): `FixedTimestep` (`1/60s` or `1/120s`), energy-capped `Suspension` (Hz + Damping Ratio, Bump/Rebound, progressive springs + bump stops, ARB, dynamic Camber/Ackermann), Simplified Pacejka `Tire` (Combined Slip, Load Sensitivity, 0–10 km/h rest stability, wheel `ω`), `Powertrain` (torque curve, turbo, M/A/DCT), and `Assists` (ABS, TCS, ESC, Launch Control, Steering Assist).
- **Multi-FPS Invariance Suite in Lune**: identical drop, acceleration, and braking verified headlessly at **20, 60, and 240 FPS**.

## `v0.4.0` — Phase 3: Roblox Runtime Solver (`Shapecast` + Studio Integration)
**Definition of Done:**
- Replace A-Chassis 1.7.2's constraint/drive solver in `packages/core` with `Shapecast` (`Spherecast`/`Blockcast`) + `ApplyImpulseAtPosition`, `Enum.Material` + `Wetness` surface mapping, and `PreRender` visual wheel interpolation.
- Reference A-Chassis vehicle & test track verified end-to-end via official Roblox Studio MCP.

## `v0.5.0` — Phase 4: Smooth Multiplayer Replication
**Definition of Done:**
- 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshot encoder/decoder using `workspace:GetServerTimeNow()`.
- ~100 ms playback buffer with `lerp`/`slerp` interpolation + velocity extrapolation on packet loss in `PreRender` via `workspace:BulkMoveTo`.
- Configurable `CollisionMode = "None" | "KinematicSolid"` for remote vehicles.

## `v0.6.0` — Phase 5: Native IAS, Audio API & Plugin SDK
**Definition of Done:**
- Migrate A-Chassis `Controls` to Roblox's native **Input Action System (IAS)** (`InputContext`, `InputAction`, `InputBinding` for keyboard, gamepad, mobile, and runtime rebinding).
- Migrate A-Chassis `Sounds` to Roblox's native **Audio API** (`AudioPlayer`, `AudioEmitter`, `Wire`) with channel routing.
- Typed `PluginContext` SDK with controlled physics hooks (`torqueMultiplier`, `brakeBias`, `rideHeightOffset`, `extraForce`), `minCoreVersion` validation, and deterministic cleanup.
- Official plugins (`Gauges`, `Sounds`, `Ignition`, `GForces`, `Aerodynamics`) rewritten strictly on `PluginContext`.

## `v1.0.0-rc.1` -> `v1.0.0` — Phase 6: Public V1 Release
**Definition of Done:**
- Frozen public `Tune`, `PluginContext`, and rig contracts (removing legacy `packages/achassis` reference scripts).
- Full performance profiling and multi-client soak testing.
- Complete public documentation (rigging guide, tuning guide, plugin authoring guide).
- Tagged GitHub Release with `OpenChassis.rbxm` and `OpenChassis-Demo.rbxl`.

## `v1.1.0+` — Post-V1 Modular Expansions
- Tire temperature & wear module.
- Solid axle & 6x6+ vehicle layouts.
- Active suspension / Air Ride drive modes.
- Optional `Server Authority` + `ImprovedPhysicsReplication` network adapter.
