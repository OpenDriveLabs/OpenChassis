# ADR-0007: Next-Gen GTA VI–Grade Physics Architecture (v2.0)

- **Status:** Accepted
- **Date:** 2026-12-19
- **Deciders:** OpenDriveLabs Maintainers
- **Extends:** [ADR-0005](./0005-clean-layered-dod-architecture.md), [ADR-0006](./0006-backward-euler-wheel-tire-coupling.md)

## Context

OpenChassis v1.0 establishes a stable, FPS-invariant Simcade vehicle platform built around simplified Pacejka curves, single-cast suspension, and client-owned snapshot replication ([ADR-0002](./0002-shapecast-suspension-and-fps-invariance.md)–[ADR-0004](./0004-snapshot-replication-and-plugin-sdk.md)). Moving toward next-generation open-world vehicle fidelity (documented across our audited research corpus in [docs/research/README.md](../research/README.md)) requires deeper physical coupling:

1. **Tire fidelity:** steady-state Magic Formula 6.1 with `LFZO` and inflation-pressure sensitivity, unconditionally stable transient carcass relaxation, physical tire deflection and puncture collapse, short-wavelength curb enveloping, 3-node thermal/wear coupling, and physical slip-power audio/VFX drivers.
2. **Chassis & driveline realism:** geometry-aware suspension kinematics (including solid axles), 3D rotational inertia and Roblox ballast calibration, ground-effect aerodynamics, torque-conserving differentials, thermally fading brakes, and speed-sensitive steering assist.
3. **Engine & networking readiness:** deterministic fixed-rate execution compatible with Roblox's `RunService:BindToSimulation` and Server Authority prediction/rollback, while keeping v1.0 Simcade experiences completely unbroken during the multi-channel rollout.

## Decision

### 1. v2.0 Next-Gen Physics Module Layer (`packages/physics/src/`)

Introduce a cohesive set of 13 pure-Luau, pure-SI physics micro-modules alongside the v1.0 Simcade modules:

| Domain | Module | Responsibility & Audited Source Basis |
|---|---|---|
| **Tires (Core)** | `MagicFormula61` | Full Pacejka MF 5.2/6.1/6.2 evaluator (`LFZO`, `PPX*`/`PPY*` pressure sensitivity, combined slip `Gxa`/`Gyk`, self-aligning torque `Mz` & pneumatic trail, `.tir` parser; validated against 1,980 points in `docs/research/validation/validate-mf61.js`). |
| **Tires (Transient)** | `TireRelaxation` | Unconditionally stable implicit-Euler carcass deflection ($\sigma_\kappa, \sigma_\alpha$), `>= 4` internal wheel substeps, low-speed standstill damping with mandatory total-force friction clamp ($\le \mu F_z$), and Coulomb stop-at-zero brake/rolling integration. |
| **Tires (Structure)** | `TireDeformation` | Series tire spring deflection ($\delta_z, \delta_y, \delta_x$, wind-up), pressure-dependent stiffness, contact patch half-length, rim strike bottom-out, and flat/punctured tire collapse driving the client `TireDeformRig` (`SkinnedMesh` bones). |
| **Tires (Road)** | `TireEnveloping` | Short-wavelength obstacle and curb traversal filtering (MF-Swift tandem-cam–style effective road height and slope) to eliminate single-ray step spikes and pothole drops. |
| **Tires (Thermals)** | `TireThermal` | 3-node thermal network (tread surface, bulk carcass, internal gas), ideal-gas hot pressure ($p_{\text{abs},2} = p_{\text{abs},1} T_2 / T_1$), viscoelastic grip window, and Archard energy-based tread wear. |
| **Tires (Data)** | `TireCatalog` | `.tir`-derived tire preset catalog (street, sport, slick, rally, off-road, run-flat, heavy, motorcycle) and surface/water/aquaplaning multipliers. |
| **Tires (Feedback)** | `TireFeedback` | Slip dissipation power ($P_{\text{slip}} = \lvert F_x V_{sx} + F_y V_{sy}\rvert$), dry stick-slip squeal volume and pitch shift (suppressed on loose/drenched surfaces), temperature-coupled smoke with FPS-invariant thermal lag, skidmark opacity/width, loose-surface/water spray, and flat-tire rim sparks (`flatRatio > 0.85` on hard surfaces), driving the client `TireVfxRig`. |
| **Suspension** | `SuspensionKinematics` | Geometry-aware Double Wishbone, MacPherson Strut, Multi-Link, and 2-DOF Solid Axle kinematics: camber/toe curves, Panhard lateral shift, roll center migration, motion ratio, progressive springs, and anti-dive/anti-squat. |
| **Aerodynamics** | `Aerodynamics` | ISA quadratic drag ($C_D A$), per-axle downforce/lift, underbody ground-effect gain with stall drop, crosswind yaw moment, and trailing-wake slipstream / dirty-air reduction. |
| **Mass & Inertia** | `InertiaBallast` | 3D CG and inertia calibration ($I_{xx}, I_{yy}, I_{zz}$), dynamic index ($I_{zz} / (m a b)$), NHTSA Static Stability Factor, quasi-static load transfer, and 3-block Roblox ballast layout respecting Roblox's `PhysicalProperties` density ceiling. |
| **Powertrain** | `Differential` | Open, clutch/viscous LSD, helical/Torsen, locked, and AWD torque-split differentials enforcing strict torque conservation ($T_L + T_R = T_{\text{in}}$). |
| **Braking** | `BrakeThermals` | Per-corner rotor heat absorption from braking power, speed-dependent convective cooling, thermal fade curve, and front/rear thermal balance. |
| **Steering** | `SteeringAssist` | Ackermann wheel angles, speed-sensitive steering gain, gamepad input filtering, counter-steer stability assist, and self-aligning torque feedback cues. |

### 2. Pure-SI Data-Oriented Design (DOD) Contracts

Every v2.0 physics module strictly enforces [ADR-0005](./0005-clean-layered-dod-architecture.md) plus explicit numerical contracts:

- **Directives & size:** begins with `--!strict`, `--!native`, and `--!optimize 2`; single responsibility; hard cap `<= 300` lines per `.luau` file.
- **Engine isolation:** zero `game`, `workspace`, `Instance`, `script`, `GetService`, `Enum`, `CFrame`, or `Vector3` dependencies inside `packages/physics/src/`. Every module executes headlessly in Lune.
- **SI-only math:** internal units are strictly `m`, `kg`, `N`, `N·m`, `rad/s`, `Pa`, `°C`/`K`, and `W`. Stud/RMU conversions remain isolated in `Units`.
- **Zero-allocation hot paths:** flat typed records (`export type`), zero `setmetatable`, and pre-allocated `solveInto` / `stepInto` entrypoints that write results into caller-owned output structs with zero per-step table allocations.
- **Numerical safety invariants:** every entrypoint sanitizes `NaN` / `±Inf` inputs, yields strictly finite clamped outputs, and produces clean zero-force / zero-feedback outputs when airborne ($F_z \le 0$) or stationary.

### 3. `BindToSimulation` & Server Authority Readiness

Per [09-roblox-engine/01-solver-timestep-and-fixed-simulation.md](../research/09-roblox-engine/01-solver-timestep-and-fixed-simulation.md), [02-simulation-apis-and-thread-safety.md](../research/09-roblox-engine/02-simulation-apis-and-thread-safety.md), and [03-networking-authority-and-replication.md](../research/09-roblox-engine/03-networking-authority-and-replication.md):

1. **Fixed 60 Hz outer step + internal substeps:** the core runs identically inside `RunService:BindToSimulation(..., Enum.StepFrequency.Hz60)` (when `Workspace.UseFixedSimulation` is enabled) or under a capped fixed-timestep accumulator on `PreSimulation` (classic `NetworkOwnership`). Wheel/tire loops substep internally (`>= 4` substeps, `<= 1/240 s`) so 20 / 60 / 120 / 240 Hz produce matching physics.
2. **Rollback determinism:** simulation code avoids unseeded `math.random()`, iterates wheels in fixed array order, and uses synchronized `time()` rather than `os.clock()`/`tick()`. Mutable state that must survive Server Authority rollback lives in predicted attributes on each wheel `Attachment` (giving each wheel its own 64-attribute replication budget instead of saturating the chassis root).
3. **Strict Simulation Access separation:** only simulation-safe APIs (`Spherecast`, `VectorForce`, `Torque`, `GetVelocityAtPosition`, `InputAction:GetState`, predicted attributes) run inside the physics callback. All client visuals and audio (`TireDeformRig`, `TireVfxRig`, `AudioRig`) run exclusively in `PreRender`/`RenderStepped`, strictly read-only on simulation state/attributes, and degrade to zero-error no-ops when optional rig instances (`Bone`, `ParticleEmitter`, `Trail`, `AudioPlayer`) are absent.

### 4. v1.0 Backwards Compatibility & Multi-Channel Rollout

Following [docs/architecture/versioning.md](../architecture/versioning.md) and [docs/roadmap.md](../roadmap.md):

- **v1.0 Simcade stability preserved:** existing v1.0 modules (`PacejkaTire`, `Tire`, `Suspension`, `Powertrain`, `Steering`, `Assists`, `SurfaceMap`), `VehicleTune` presets, zero-script vehicle rig conventions, and `PluginContext` SDK contracts remain untouched and fully supported for `v1.x` production experiences.
- **Side-by-side additive graduation:** v2.0 modules land additively in `packages/physics/src/` and `packages/core/src/Client/`, verified immediately in CI before becoming default runtime wiring.
- **Channel promotion gates:** v2.0 runtime orchestration progresses strictly through `v2.0.0-alpha.N` (internal physics validation), `v2.0.0-beta.N` (opt-in community testing), `v2.0.0-rc.N` (API freeze & clean-install soak), and `v2.0.0` (stable), preventing regressions for live v1.0 adopters while delivering early access to next-gen mechanics.

## Consequences

### Positive
- Complete, modular, research-backed vehicle physics suite executable and benchmarkable headlessly in Lune without Studio overhead.
- Predictable zero-GC hot paths suitable for native Luau compilation and multi-vehicle servers.
- Clean migration path from classic `NetworkOwnership` to `BindToSimulation` + Server Authority without rewriting physics math.
- Visual/audio rigs (`TireDeformRig`, `TireVfxRig`) remain optional, additive, and thread-safe for both local and remote vehicles.

### Negative / Trade-offs
- Maintaining v1.0 Simcade alongside v2.0 modules temporarily expands the surface area of `packages/physics/src/` and its test suite until v2.0 reaches stable maturity.
- Strict zero-allocation `solveInto` APIs and per-wheel attribute budgeting require more upfront wiring discipline in the v2.0 orchestrator than ad-hoc table passing.

### Compliance & Verification
- **Static & type gates (`.\scripts\check.ps1`):** `stylua --check`, `selene` (zero warnings), `luau-lsp analyze --platform=standard` on `packages/physics/src/`, `luau-lsp analyze --platform=roblox` with sourcemap on all packages, and `scripts/check-docs-sync.luau` enforcing `<= 300` lines per `.luau` file.
- **Headless physics & invariant tests (`lune run packages/physics/tests/run.luau`):** per-subsystem unit suites (including `TireFeedbackTests.luau`), conservation/symmetry checks, NaN/airborne fuzzing, FPS invariance across `20 / 60 / 120 / 240 Hz`, and `Harness.benchmarkHotPath` p95/GC budgets.
- **Autonomous fuzz/audit & Studio verification:** `.\scripts\bug-hunt.ps1` and `.\scripts\drivebench.ps1` against the Cloud Place (`OpenChassis Test`).
