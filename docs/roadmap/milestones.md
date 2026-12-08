# Versioned Roadmap & Milestones

OpenChassis follows **SemVer 2.0.0** (`MAJOR.MINOR.PATCH[-prerelease]`) with strict phase gates. A milestone closes only when all automated checks (`stylua`, `selene`, `luau-lsp analyze`, and `lune` tests) and Studio MCP validations pass.

## `v0.1.0` — Phase 0: Foundation
**Definition of Done:**
- Monorepo layout (`packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Rokit toolchain pinned (`rojo`, `luau-lsp`, `selene`, `stylua`, `lune`, `pesde`).
- CI, Release (`.rbxm`/`.rbxl`), and Docs (GitHub Pages) workflows configured.
- Governance files (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE` MPL-2.0).
- Docs-as-Vault with ADRs `0001`–`0004` and 3 custom `.agents/skills/`.
- `Version.luau` and `Units.luau` passing initial Lune smoke tests.

## `v0.2.0` — Phase 1: Pure Physics Core (`packages/physics`)
**Definition of Done:**
- `FixedTimestep` accumulator (`1/60s` or `1/120s` step).
- Axle-oriented suspension solver (Hz + Damping Ratio auto-calibration, asymmetric Bump/Rebound, progressive springs + bump stops, Anti-Roll Bars, dynamic Camber/Ackermann/Anti-Dive/Anti-Squat, energy-capped impulse clamping).
- Simplified Pacejka tire solver (B, C, D, E), Combined Slip (Kamm ellipse), Tire Load Sensitivity, camber grip modulation, low-speed static transition (0–10 km/h), real wheel rotational inertia (`ω`).
- Powertrain (torque/power curve, turbo lag & wastegate, clutch, Manual/Automatic/DCT, rev limiter).
- Driving assists (ABS, TCS, ESC, Launch Control, keyboard/mobile steering assist).
- **Multi-FPS Invariance Suite in Lune**: identical acceleration, braking, and drop tests verified at **20, 60, and 240 FPS** within tolerance.

## `v0.3.0` — Phase 2: Roblox Runtime (`packages/core`)
**Definition of Done:**
- Centralized `VehicleRegistry` discovering `CollectionService` `Vehicle` tags and loading centralized `TuneId` definitions (zero scripts inside car models).
- `Shapecast` (`Spherecast`/`Blockcast`) ground contact + `ApplyImpulseAtPosition` solver integration.
- Surface friction presets mapped from `Enum.Material` + `Wetness` attribute.
- `PreRender` visual wheel interpolation (smooth up to 240 Hz).
- Reference demo vehicle & test track verified end-to-end via official Roblox Studio MCP.

## `v0.4.0` — Phase 3: Smooth Multiplayer Replication
**Definition of Done:**
- 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshot encoder/decoder using `workspace:GetServerTimeNow()`.
- ~100 ms playback buffer with `lerp`/`slerp` interpolation + velocity extrapolation on packet loss in `PreRender` via `workspace:BulkMoveTo`.
- Configurable `CollisionMode = "None" | "KinematicSolid"` for remote vehicles.

## `v0.5.0` — Phase 4: Native Input, Audio API & Plugin SDK
**Definition of Done:**
- Native **Input Action System (IAS)** integration (`InputContext`, `InputAction`, `InputBinding` for keyboard, gamepad, mobile, and runtime rebinding).
- Native **Audio API** integration (`AudioPlayer`, `AudioEmitter`, `Wire`) with channel routing.
- Typed `PluginContext` SDK with controlled physics hooks (`torqueMultiplier`, `brakeBias`, `rideHeightOffset`, `extraForce`), `minCoreVersion` validation, and deterministic cleanup.
- Official reference plugins (Telemetry HUD, Engine/Tire Audio).

## `v1.0.0-rc.1` -> `v1.0.0` — Phase 5: Public V1 Release
**Definition of Done:**
- Frozen public `Tune`, `PluginContext`, and rig contracts.
- Full performance profiling and multi-client soak testing.
- Complete public documentation (rigging guide, tuning guide, plugin authoring guide).
- Tagged GitHub Release with `OpenChassis.rbxm` and `OpenChassis-Demo.rbxl`.

## `v1.1.0+` — Post-V1 Modular Expansions
- Tire temperature & wear module.
- Solid axle & 6x6+ vehicle layouts.
- Active suspension / Air Ride drive modes.
- Optional `Server Authority` + `ImprovedPhysicsReplication` network adapter.
