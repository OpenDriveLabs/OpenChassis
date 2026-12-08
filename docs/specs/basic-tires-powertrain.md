# Spec: Phase 3 — Basic Tires, Steering & Powertrain

- **Phase / Target Version:** `v0.4.0` — Phase 3: Basic Tires, Steering & Powertrain
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Deliver a pure-SI, FPS-invariant (`20 / 60 / 240 FPS`) basic tire force, Ackermann steering geometry, braking, and 3-point torque-curve + multi-gear powertrain solver in `packages/physics`, integrated into `packages/core/src/Client` and replacing the interim Phase 2 `ContactTractionController` and legacy A-Chassis drive controllers (`EngineController`, `ClutchController`, `TransmissionController`, `SteeringController`).

Included in Phase 3:
- Pure SI `Tire` solver (`packages/physics/src/Tire.luau`) with longitudinal traction, rolling resistance, energy-capped braking, rest micro-damping, smooth low-speed lateral transition, and friction-circle saturation (`--!strict --!native --!optimize 2`).
- Pure SI `Steering` solver (`packages/physics/src/Steering.luau`) with speed-sensitive steering decay, FPS-invariant rate limiting (`1/s`), and geometric Ackermann inner/outer wheel angles.
- Pure SI `Powertrain` solver (`packages/physics/src/Powertrain.luau`) with a smooth 3-point piecewise quadratic torque curve (Idle -> Peak -> Redline), multi-gear + Reverse ratios, automatic D <-> R switching at rest, rev limiter hysteresis, exponential RPM response, aerodynamic drag, and brake/engine-brake distribution.
- Extracted `PhysicsTuneTypes.luau` and `Tunes/DefaultPhysics.luau` so `TuneTypes.luau` and `Tunes/Default.luau` remain `<= 300 lines`.
- Client `VehicleDriveController.luau` integrating `SuspensionRuntime`, `Steering`, `Powertrain`, and `Tire` via `BasePart:GetVelocityAtPosition` and `BasePart:ApplyImpulseAtPosition`.
- Lune unit, 20 / 60 / 240 FPS invariance, and hot-path benchmark tests (`packages/physics/tests/TirePowertrainTests.luau`) plus Studio `DriveBench` check `Phase3TirePowertrainCheck`.

**Out of scope for Phase 3 (deferred to Phase 4 `v0.5.0`):**
- Simplified Pacejka Magic Formula (`B, C, D, E`), Kamm friction ellipse with load sensitivity, and dynamic camber gain.
- Per-wheel rotational inertia (`ω`) integration.
- Anti-Roll Bars (ARB), Anti-Dive / Anti-Squat, Turbo/Supercharger boost curves, and `SurfaceMap` (`Enum.Material` + `Wetness`).
- ABS, TCS, and ESC active interventions.

## 2. References & Sources (No Coding From Memory)
- **Vehicle Dynamics / Math Literature:**
  - Thomas D. Gillespie, *Fundamentals of Vehicle Dynamics* (SAE International):
    - Kinematic Ackermann steering geometry for turning radius $R$, wheelbase $L$, track width $W$:
      $$\cot\delta_{\text{out}} - \cot\delta_{\text{in}} = \frac{W}{L}$$
    - Tire lateral force saturation with slip angle $\alpha = \arctan2(v_y, \max(|v_x|, v_{\text{thresh}}))$ and friction circle $\sqrt{F_x^2 + F_y^2} \le \mu F_z$.
    - Rolling resistance $F_{rr} = C_{rr} F_z$ and aerodynamic drag $F_{\text{aero}} = -\frac{1}{2}\rho C_d A \, v_x |v_x|$.
  - William F. Milliken & Douglas L. Milliken, *Race Car Vehicle Dynamics* (SAE International):
    - Low-speed lateral damping transition to avoid $\alpha$ singularity as $v_x \to 0$.
    - Driveline wheel torque $T_{\text{wheel}} = T_{\text{eng}} \cdot G_{\text{gear}} \cdot G_{\text{final}} \cdot \eta_{\text{drivetrain}}$.
- **Official Roblox Creator Docs / API Reference:**
  - `BasePart:GetVelocityAtPosition(position: Vector3): Vector3` (returns world linear velocity at `position` in `studs/s`; multiply by `Units.METERS_PER_STUD` for `m/s`).
  - `BasePart:ApplyImpulseAtPosition(impulse: Vector3, position: Vector3)` (applies `RMU·studs/s`; scale SI `N·s` impulse by `Units.FORCE_N_TO_ROBLOX`).
  - `Motor6D.C0`: wheel steering uses `CFrame.Angles(0, -corner.steerAngleRad, 0)` where positive `steerAngleRad` turns right (`+X`).
- **Existing Codebase Baseline:**
  - `packages/physics/src/Units.luau`, `packages/physics/src/Suspension.luau`, `packages/physics/src/FixedTimestep.luau`.
  - `packages/core/src/Shared/SuspensionRuntime.luau`, `packages/core/src/Client/DriveSession.luau`.

## 3. Mathematical Model & Exact Formulas (SI)
Local vehicle axes: Forward = `-Z` (`LookVector`), Right = `+X` (`RightVector`), Up = `+Y` (`UpVector`). Positive `steerAngleRad` = right turn (`+X`).

### 3.1 Basic Tire Solver (`Tire.luau`)
Given corner normal force $F_z > 0$, corner mass $m_c > 0$, wheel radius $R > 0$, contact-plane velocities $v_{\text{long}}, v_{\text{lat}}$ (`m/s`), drive torque $T_{\text{drive}}$ (`N·m`), brake torque $T_{\text{brake}} \ge 0$ (`N·m`), and step $\Delta t > 0$:

1. **Drive & Rolling Resistance:**
   $$F_{\text{drive}} = \frac{T_{\text{drive}}}{R}, \qquad F_{\text{roll}} = -C_{rr} F_z \operatorname{clamp}\left(\frac{v_{\text{long}}}{0.5}, -1, 1\right)$$
2. **Energy-Capped Braking & Free-Rest Micro-Damping:**
   $$v_{\text{pred}} = v_{\text{long}} + \frac{F_{\text{drive}} + F_{\text{roll}}}{m_c}\Delta t$$
   If $T_{\text{brake}} > 0$:
   $$F_{\text{brake}} = -\operatorname{sign}(v_{\text{pred}}) \min\left(\frac{T_{\text{brake}}}{R},\, \frac{m_c |v_{\text{pred}}|}{\Delta t}\right)$$
   When $T_{\text{drive}} = 0$, $T_{\text{brake}} \le 0$, and $|v_{\text{long}}| < 0.25\text{ m/s}$:
   $$F_{\text{rest}} = -\frac{m_c}{\Delta t}\left(1 - e^{-r_{\text{rest}} \Delta t}\right) v_{\text{long}}$$
   $$F_{x,\text{raw}} = F_{\text{drive}} + F_{\text{roll}} + F_{\text{brake}} + F_{\text{rest}}$$
3. **Smooth Low-Speed Lateral Transition & Energy Cap:**
   $$\alpha = \arctan2\left(v_{\text{lat}},\, \max(|v_{\text{long}}|,\, v_{\text{low}})\right)$$
   $$F_{y,\text{slip}} = -\mu F_z \tanh\left(\frac{C_{\alpha,\text{norm}} \cdot \alpha}{\max(\mu, 10^{-4})}\right)$$
   $$F_{y,\text{visc}} = -\frac{m_c}{\Delta t}\left(1 - e^{-r_{\text{lat}} \Delta t}\right) v_{\text{lat}}$$
   $$t = \operatorname{clamp}\left(\frac{|v_{\text{long}}|}{v_{\text{low}}}, 0, 1\right), \quad w = t^2(3 - 2t), \quad F_{y,\text{raw}} = (1 - w) F_{y,\text{visc}} + w F_{y,\text{slip}}$$
   When $F_{y,\text{raw}}$ opposes $v_{\text{lat}}$, clamp $|F_{y,\text{raw}}| \le m_c |v_{\text{lat}}| / \Delta t$.
4. **Friction Circle Saturation:**
   $$F_{\max} = \mu F_z, \qquad F_{\text{mag}} = \sqrt{F_{x,\text{raw}}^2 + F_{y,\text{raw}}^2}$$
   If $F_{\text{mag}} > F_{\max}$ and $F_{\text{mag}} > 10^{-6}$, scale $(F_x, F_y) = (F_{x,\text{raw}}, F_{y,\text{raw}}) \cdot \frac{F_{\max}}{F_{\text{mag}}}$.
   Output impulses $J_x = F_x \Delta t$, $J_y = F_y \Delta t$, slip angle $\alpha$, and `gripUtilization` $= F_{\text{mag}} / \max(F_{\max}, 10^{-6})$.

### 3.2 Ackermann Steering Solver (`Steering.luau`)
- **Speed-sensitive max angle & rate:**
  $$s_{\text{angle}} = 1 - \operatorname{clamp}\left(\frac{v}{v_{\text{decay}}}, 0, 1 - r_{\min}\right), \qquad \delta_{\max} = \delta_{0} \cdot s_{\text{angle}}$$
  FPS-invariant steering state update using `steerRatePerSec` (away from 0) and `returnRatePerSec` (toward 0), scaled by speed rate decay.
- **Geometric Ackermann (`L` wheelbase, `W` track width, factor $k_A \in [0, 1.5]$):**
  With $\delta = |\delta_{\text{center}}| > 10^{-5}$, turning radius $R = L / \tan\delta$:
  $$\delta_{\text{in,full}} = \arctan\left(\frac{L}{\max(R - 0.5 W,\, 0.25 L)}\right), \qquad \delta_{\text{out,full}} = \arctan\left(\frac{L}{R + 0.5 W}\right)$$
  $$\delta_{\text{in}} = \delta + k_A(\delta_{\text{in,full}} - \delta), \qquad \delta_{\text{out}} = \delta + k_A(\delta_{\text{out,full}} - \delta)$$
  For right turns ($\delta_{\text{center}} > 0$): `leftRad = out`, `rightRad = in`; for left turns ($\delta_{\text{center}} < 0$): `leftRad = -in`, `rightRad = -out`.

### 3.3 Basic Powertrain Solver (`Powertrain.luau`)
- **Piecewise Quadratic 3-Point Torque Curve ($T_{\text{idle}}, T_{\text{peak}}, T_{\text{redline}}$):**
  For $\text{RPM} \in [\text{RPM}_{\text{idle}}, \text{RPM}_{\text{peak}}]$:
  $$u = \operatorname{clamp}\left(\frac{\text{RPM} - \text{RPM}_{\text{idle}}}{\text{RPM}_{\text{peak}} - \text{RPM}_{\text{idle}}}, 0, 1\right), \quad T = T_{\text{peak}} - (T_{\text{peak}} - T_{\text{idle}})(1 - u)^2$$
  For $\text{RPM} \in (\text{RPM}_{\text{peak}}, \text{RPM}_{\text{redline}}]$:
  $$u = \operatorname{clamp}\left(\frac{\text{RPM} - \text{RPM}_{\text{peak}}}{\text{RPM}_{\text{redline}} - \text{RPM}_{\text{peak}}}, 0, 1\right), \quad T = T_{\text{peak}} - (T_{\text{peak}} - T_{\text{redline}}) u^2$$
  Returns $0$ if $\text{RPM} > \text{RPM}_{\text{redline}}$.
- **Gearbox & Auto Logic:**
  `gear == -1` uses `-reverseRatio`; `gear == 0` is Neutral; `gear >= 1` uses `gearRatios[gear]`.
  In `autoMode`:
  - At rest ($|v_{\text{long}}| < 1.2\text{ m/s}$): pressing brake (`rawBrake > 0.1`, `rawThrottle <= 0.05`) shifts from `gear >= 0` to `-1`; pressing throttle (`rawThrottle > 0.1`, `rawBrake <= 0.05`) shifts from `gear <= 0` to `1`.
  - In Reverse (`gear == -1`) in `autoMode`, pedals swap (`throttleOut` driven by `brakeSmoothed`, `brakeOut` driven by `throttleSmoothed`) so holding `S`/`Down` drives smoothly in reverse and `W`/`Up` brakes to rest.
  - Upshift when `rpm >= shiftUpRpm` and `throttleOut > 0.15`; downshift when predicted lower-gear wheel RPM `< shiftDownRpm`.
- **Wheel Torque & Drag:**
  $$T_{\text{wheel}} = T_{\text{eng}}(\text{RPM}) \cdot \text{throttle}_{\text{eff}} \cdot G_{\text{gear}} \cdot G_{\text{final}} \cdot \eta_{\text{drivetrain}}, \qquad F_{\text{aero}} = -k_{\text{aero}} v_{\text{long}} |v_{\text{long}}|$$

## 4. Expected Behavior & Edge Cases
- **0 km/h / Rest State:** Smooth viscous lateral damping + rest longitudinal micro-damping hold the vehicle stationary (`< 0.5 m` drift) with zero division-by-zero jitter.
- **Slopes & Hill Hold:** Under parking brake or service brake on `15°` slopes, energy-capped braking holds the vehicle cleanly; under throttle, drivetrain torque climbs smoothly.
- **Multi-FPS Bounds (20 / 60 / 240 FPS):** Exponential RPM/damping updates and rate-limited inputs produce near-identical trajectories across 20, 60, and 240 FPS in Lune.
- **Invalid / Missing Configs:** Zero/negative `dt`, `cornerMassKg`, `wheelRadiusMeters`, or airborne corners return zero forces/impulses with zero `NaN`/`Inf`.

## 5. Verification Plan
1. **Static & Lune Unit Tests (`.\scripts\check.ps1`):**
   - StyLua, Selene, Umbilical sourcemap, Luau LSP (`standard` on `packages/physics/src`, `roblox` on all packages), `lune run packages/physics/tests/run.luau`, and `lune run scripts/check-docs-sync.luau` (`<= 300` lines per `.luau` file).
   - Lune `TirePowertrainTests`: rest hold, 15° hill-hold, 20 FPS braking energy cap, friction-circle saturation, Ackermann geometry & 20/60/240 FPS steering invariance, powertrain curve/shifting/20-60-240 FPS longitudinal invariance, and 5,000-iteration hot-path benchmark (`p95 <= 0.05 ms`, `<= 128 KB` GC delta).
2. **Mandatory Roblox Studio Drive Test (Umbilical):**
   - Run headless `umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","Phase2ShapecastCheck","Phase3TirePowertrainCheck","RestStability","StraightAcceleration","StepSteerLeftRight","BrakeAndReverse","SuspensionDrop","SuspensionBumps","SuspensionSlope","ProfilerSanity"]}' --json`.
   - Assert `ok == true`, `value.passed == true`, zero errors/warnings, all 13 checks pass, and `violations == {}`.
