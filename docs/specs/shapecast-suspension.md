# Spec: Phase 2 — Basic Shapecast Suspension

- **Phase / Target Version:** `v0.3.0` — Phase 2: Basic Shapecast Suspension
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Deliver an FPS-invariant (`20 / 60 / 240 FPS`), pure-SI `FixedTimestep` accumulator and `Suspension` solver in `packages/physics`, integrated into Roblox Studio via `Workspace:Spherecast` + `BasePart:ApplyImpulseAtPosition` and `RunService.PreRender` interpolated `Motor6D` visual wheel sync (`WheelVisualMotor`) across both unoccupied server vehicles and active client-driven vehicles.

Included in Phase 2:
- Pure SI `FixedTimestep` accumulator (`packages/physics/src/FixedTimestep.luau`).
- Pure SI quarter-car `Suspension` solver (`packages/physics/src/Suspension.luau`) with natural frequency (`Hz`) corner-mass auto-calibration, optional manual SI overrides, asymmetric Bump/Rebound energy-capped exponential damping, and progressive soft bump stops.
- Extended `TuneTypes` + `Tunes.Default` with `ShapecastSuspension` parameters.
- Shared `SuspensionRuntime` (`packages/core/src/Shared/SuspensionRuntime.luau`) driving `Workspace:Spherecast`, `BasePart:GetVelocityAtPosition`, `BasePart:ApplyImpulseAtPosition`, parked damping, and `PreRender` visual wheel interpolation.
- Removal of legacy physical wheel/spring constraints (`#SA`, `#SB`, `SpringConstraint`, `#AV`, `#BV`, `Arm`, `Base`, `Axle`, `AxleP`) in `WheelRigBuilder`, replacing them with non-collidable, massless visual wheels driven by `Motor6D` (`WheelVisualMotor`).
- Interim Phase 2 `ContactTractionController` bridging `EngineController`/`TransmissionController`/`SteeringController` to Shapecast `Fz` so `DemoCar` drives cleanly until Phase 3 replaces the tire/powertrain solver.
- Multi-FPS Lune tests (`20 / 60 / 240 FPS`) + Proving Ground DriveBench checks (`Phase2ShapecastCheck`, `SuspensionBumps`, `SuspensionSlope`).

**Out of scope for Phase 2:**
- Simplified Pacejka tire curves, combined slip (Kamm ellipse), and wheel rotational inertia `ω` (`Phase 3–4`).
- Anti-Roll Bars (ARB), dynamic Camber/Ackermann geometry, Anti-Dive/Anti-Squat (`Phase 4`).
- Multiplayer binary `buffer` snapshot replication (`Phase 5`).
- Native IAS, Audio API, and `PluginContext` SDK migrations (`Phase 6`).

## 2. References & Sources (No Coding From Memory)
- **Vehicle Dynamics / Math Literature:**
  - Thomas D. Gillespie, *Fundamentals of Vehicle Dynamics* (SAE International) & William F. Milliken / Douglas L. Milliken, *Race Car Vehicle Dynamics*:
    - Quarter-car natural frequency stiffness: $k = m_c (2\pi f_n)^2$
    - Critical damping & damping coefficient: $c_{\text{crit}} = 2 m_c \omega_n$, $c = \zeta c_{\text{crit}} = 2 \zeta m_c \omega_n$
    - Static equilibrium deflection: $x_{\text{static}} = g / \omega_n^2$
    - Exact zero-overshoot discrete exponential damping factor over step $\Delta t$: $1 - e^{-(c / m_c)\Delta t}$
- **Official Roblox Creator Docs / API Reference:**
  - `Workspace:Spherecast(position: Vector3, radius: number, direction: Vector3, params: RaycastParams?): RaycastResult?`: sweeps a sphere of `radius` studs along `direction`; `RaycastResult.Distance` is the travel distance of the sphere center, `Normal` is the surface normal, `Position` is the world contact point, and `Material` is the `Enum.Material`. Returns `nil` if the sphere already intersects geometry at `position`, requiring an upward origin margin `CastStartMarginMeters`.
  - `BasePart:GetVelocityAtPosition(position: Vector3): Vector3`: returns linear velocity at world `position` in `studs/s`.
  - `BasePart:ApplyImpulseAtPosition(impulse: Vector3, position: Vector3)`: applies instantaneous impulse in `RMU·studs/s` (`N·s * Units.FORCE_N_TO_ROBLOX`) at world `position`.
  - `BasePart.AssemblyMass`: total rigid-body assembly mass in RMU (`1 RMU = 21.952 kg`).
  - `Motor6D`: `Part0` (`DriveSeat`), `Part1` (`wheel`), `C0` updated in `RunService.PreRender`.
- **Existing Codebase Baseline:**
  - `packages/physics/src/Units.luau` (`METERS_PER_STUD = 0.28`, `STUDS_PER_METER = 1 / 0.28`, `KG_PER_RMU = 21.952`, `FORCE_N_TO_ROBLOX`).
  - `packages/core/src/Server/WheelRigBuilder.luau`, `ChassisInitializer.luau`, `packages/core/src/Client/DriveSession.luau`.

## 3. Mathematical Model & Exact Formulas (SI)
Local vehicle axes: Forward = `-Z`, Right = `+X`, Up = `+Y`.

### 3.1 Corner Mass & Calibration
Given total vehicle mass $M$ (`kg`), front weight ratio $w_f \in [0.05, 0.95]$, front wheel count $N_f \ge 1$, rear wheel count $N_r \ge 1$:
$$m_{\text{front}} = \frac{M \cdot w_f}{\max(N_f, 1)}, \qquad m_{\text{rear}} = \frac{M \cdot (1 - w_f)}{\max(N_r, 1)}$$

For each corner with mass $m_c$ (`kg`), natural frequency $f_n$ (`Hz`), bump damping ratio $\zeta_{\text{bump}}$, rebound damping ratio $\zeta_{\text{rebound}}$, gravity $g$ (`m/s^2`):
$$\omega_n = 2\pi f_n$$
$$k = \text{stiffnessNmOverride} \text{ or } m_c \omega_n^2$$
$$c_{\text{bump}} = \text{dampingBumpNsmOverride} \text{ or } 2 \zeta_{\text{bump}} m_c \omega_n$$
$$c_{\text{rebound}} = \text{dampingReboundNsmOverride} \text{ or } 2 \zeta_{\text{rebound}} m_c \omega_n$$
$$x_{\text{static}} = \frac{m_c g}{\max(k, 10^{-6})}$$

### 3.2 Contact & Energy-Capped Spring-Damper Solve
> Current solver and contact classification: [wheel-contact-edge-force](./wheel-contact-edge-force.md) §3.1 and §3.3 (since v0.8.1).

Let $L_{\text{rest}}$ be `restLengthMeters`, $d_{\text{hit}}$ be the cast travel minus `CastStartMarginMeters`, $v_c = -(\mathbf{v}_{\text{contact}} \cdot \hat{\mathbf{n}})$ (`m/s`), and $\Delta t$ (`s`) be the fixed physics step:

1. **Ground Guard:** If not `grounded`, `surfaceNormalDotUp <= 0.1`, $\Delta t \le 0$, or $m_c \le 0$, output `grounded = false`, `wheelTravelMeters = L_rest`, and all forces/impulses `= 0`.
2. **Compression:**
   $$d_{\text{wheel}} = \operatorname{clamp}(d_{\text{hit}},\, 0,\, L_{\text{rest}}), \qquad x = \operatorname{clamp}(L_{\text{rest}} - d_{\text{hit}},\, 0,\, L_{\text{rest}})$$
3. **Stability-Capped Spring:**
   $$k_{\text{eff}} = \min\left(k,\, \frac{m_c}{\Delta t^2}\right), \qquad F_{\text{spring}} = k_{\text{eff}} \cdot x$$
4. **Progressive Soft Bump Stop:**
   With $r_{\text{bump}} = \operatorname{clamp}(\text{bumpStopRatio}, 0.1, 0.99)$ and $s_{\text{bump}} = \max(\text{bumpStopStiffnessRatio}, 0)$:
   $$z_{\text{bump}} = \max\left(L_{\text{rest}} (1 - r_{\text{bump}}),\, 0.01\right), \qquad \delta_b = \max(0,\, x - L_{\text{rest}} r_{\text{bump}})$$
   $$F_{\text{bump}} = k_{\text{eff}} \cdot s_{\text{bump}} \cdot \frac{\delta_b^2}{z_{\text{bump}}}$$
5. **Energy-Capped Exponential Damper:**
   $$c = \begin{cases} c_{\text{bump}}, & v_c \ge 0 \\ c_{\text{rebound}}, & v_c < 0 \end{cases}$$
   $$F_{\text{damper}} = \frac{m_c}{\Delta t}\left(1 - e^{-\frac{c}{m_c}\Delta t}\right) v_c$$
   For all $\Delta t > 0$ and $c \ge 0$, $0 \le 1 - e^{-(c/m_c)\Delta t} < 1$, guaranteeing $|F_{\text{damper}} \Delta t| < m_c |v_c|$ (the damper can never reverse velocity or inject energy at 20 FPS or during stutter frames).
6. **Unilateral Normal Force & Impulse:**
   $$F_z = \max(0,\, F_{\text{spring}} + F_{\text{bump}} + F_{\text{damper}}), \qquad J_z = F_z \cdot \Delta t$$

### 3.3 Roblox World Integration (`SuspensionRuntime`)
> Since v0.8.1, the queries and the force direction (supporting face normal) are in [wheel-contact-edge-force](./wheel-contact-edge-force.md) §0 and §3.4.

- Mount position in `weightBrick` local space: $\mathbf{p}_{\text{mount,local}} = \mathbf{p}_{\text{design,local}} + (0,\, (L_{\text{rest}} - x_{\text{static}}) \cdot \text{STUDS\_PER\_METER},\, 0)$.
- Cast origin: $\mathbf{o} = \mathbf{p}_{\text{mount,world}} + \hat{\mathbf{u}} \cdot m_{\text{margin,studs}}$; cast vector: $-\hat{\mathbf{u}} \cdot (m_{\text{margin,studs}} + L_{\text{rest,studs}})$.
- Impulse applied to `weightBrick`: $\mathbf{J}_{\text{rbx}} = \hat{\mathbf{n}} \cdot (J_z \cdot \text{FORCE\_N\_TO\_ROBLOX})$ at `result.Position`.
- Visual `Motor6D.C0` interpolation in `PreRender` using `alpha = FixedTimestep.alpha`:
  $$\Delta y_{\text{studs}} = ((L_{\text{rest}} - x_{\text{static}}) - d_{\text{interp}}) \cdot \text{STUDS\_PER\_METER}$$
  $$\text{C0} = \text{Translate}(0, \Delta y_{\text{studs}}, 0) \cdot \text{designC0} \cdot R_y(-\theta_{\text{steer}}) \cdot R_x(\text{spinSign} \cdot \theta_{\text{spin}})$$

## 4. Expected Behavior & Edge Cases
- **0 km/h / Rest State:** Unoccupied vehicles (server-owned) and stationary occupied vehicles apply `stepParkedDamping` / energy-capped traction damping so the chassis settles to rest height without drift, bounce, or belly-drop.
- **Slopes & Bumps:** `Spherecast` contact normals project traction forces onto the ramp plane (`Ramp15`) and absorb `5 / 10 / 20 cm` bumps via spring + progressive bump stop without flipping or snagging.
- **Initial Overlap Guard:** `CastStartMarginMeters = 0.25 m` prevents `Workspace:Spherecast` from returning `nil` when a wheel reaches or passes full compression.
- **Multi-FPS Bounds (20 / 60 / 240 FPS):** `FixedTimestep.advance` clamps `frameDt <= maxFrameDt` (`0.1 s`) and substeps `<= maxSubstepsPerFrame` (`6`) with spiral-of-death accumulator clamping; exponential damping prevents velocity reversal even under large `dt`.
- **Invalid / Missing Configs:** Zero or negative `dt`, `cornerMassKg`, or `restLengthMeters` safely outputs zero force without `NaN`/`Inf`.

## 5. Verification Plan
1. **Static & Lune Unit Tests:**
   - Run `.\scripts\check.ps1` (`stylua --check`, `selene`, `umbilical sourcemap`, `luau-lsp analyze` standard + roblox, `lune run packages/physics/tests/run.luau`).
   - Lune assertions: mass-invariant `staticSagMeters` across 800 / 1440 / 2800 kg; equilibrium, airborne, rebound-clamp, steep-surface, and bump-stop tests; direct 20 FPS / stutter energy-cap stability test; 20 / 60 / 240 FPS `FixedTimestep` drop-and-settle invariance within `1e-6`; 5,000 × 4-corner hot-path benchmark `p95 <= 0.05 ms` and `<= 128 KB` GC delta.
2. **Mandatory Roblox Studio Drive Test (Umbilical):**
   - Run single-pass headless `umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","Phase2ShapecastCheck","RestStability","StraightAcceleration","StepSteerLeftRight","BrakeAndReverse","SuspensionDrop","SuspensionBumps","SuspensionSlope","ProfilerSanity"]}' --json`.
   - Assert `ok == true`, `value.passed == true`, zero errors/warnings, all maneuvers pass, and `violations == {}` under `Profiler.DEFAULT_BUDGETS`.
   - Capture final Phase 2 visual `screen_capture` via Studio MCP in Play mode.
