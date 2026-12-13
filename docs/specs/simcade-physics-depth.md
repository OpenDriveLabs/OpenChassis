# Spec: Phase 4 — Simcade Physics Depth (Pacejka, ARB, Wheel ω, SurfaceMap & Assists)

- **Phase / Target Version:** `v0.5.0` — Phase 4: Simcade Physics Depth
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Deliver the Phase 4 (`v0.5.0`) Simcade vehicle dynamics upgrade in pure SI Luau (`packages/physics/src/`, `--!strict --!native --!optimize 2`) and integrate it into `packages/core/src/`, replacing the Phase 3 linear-saturation tire approximation with real wheel rotational dynamics, Simplified Pacejka Combined Slip, Load Sensitivity, Dynamic Camber, Anti-Roll Bars, Surface/Compound friction mapping, Forced Induction + DCT shifting, and electronic stability assists (ABS, TCS, ESC, Launch Control).

Included in Phase 4:
- **`SurfaceMap` (`packages/physics/src/SurfaceMap.luau`):** Material + wetness (`[0, 1]`) + 6 compound presets (`Street`, `Sport`, `SemiSlick`, `Slick`, `Drift`, `OffRoad`) resolving longitudinal/lateral grip scale, cornering stiffness scale, and rolling resistance multiplier.
- **`PacejkaTire` (`packages/physics/src/PacejkaTire.luau`):** Simplified Pacejka Magic Formula (`B, C, D, E`), Kamm-circle Combined Slip, nonlinear Tire Load Sensitivity, Dynamic Camber thrust & grip loss, smooth low-speed viscous/static regime (`0..v_low`), energy-capped braking, and semi-implicit per-wheel rotational inertia (`ω`) integration.
- **`Suspension` extensions (`packages/physics/src/Suspension.luau`):** Axle Anti-Roll Bar (ARB) roll-stiffness coupling and symmetric Dynamic Camber geometry.
- **`ForcedInduction` (`packages/physics/src/ForcedInduction.luau`) & `Powertrain` extensions:** Turbocharger spool/boost and Supercharger boost, `Auto` / `DCT` (fast shift with partial torque retention) / `Manual` transmission modes, and Launch Control RPM hold.
- **`Assists` (`packages/physics/src/Assists.luau`):** Slip-ratio ABS, driven-slip TCS, Launch Control modulation, and bicycle-model yaw-rate ESC with outer-front corrective braking.
- **Core integration & Proving Ground:** `Simcade` tune schema (`PhysicsTuneTypes.luau`, `Tunes/DefaultPhysics.luau`, `Tunes/Default.luau`), `SuspensionCornerInit.luau`, `SuspensionRuntime.luau`, `CornerTractionStep.luau`, `VehicleDriveController.luau`, Lune 20/60/240 FPS + benchmark suite, and Studio `DriveBench` (`Phase4SimcadeCheck`, `SurfaceGripComparison`).

**Out of scope for Phase 4:**
- Multiplayer snapshot networking and `BulkMoveTo` interpolation (`Phase 5`, `v0.6.0`).
- Input Action System (IAS), Audio API, and `PluginContext` SDK (`Phase 6`, `v0.7.0`).
- Tire temperature degradation & wear (`Post-V1`).

## 2. References & Sources (No Coding From Memory)
- **Vehicle Dynamics / Math Literature:**
  - Hans B. Pacejka, *Tire and Vehicle Dynamics* (3rd ed., Butterworth-Heinemann):
    - Magic Formula: $y(x) = D \sin\big(C \arctan\big(B x - E(B x - \arctan(B x))\big)\big)$.
    - Combined slip normalization (`κ / κ_opt`, `α / α_opt`) and friction-ellipse decomposition.
    - Tire load sensitivity: peak friction coefficient $\mu(F_z)$ decreases monotonically as normal load $F_z$ exceeds reference load $F_{z0}$.
  - William F. Milliken & Douglas L. Milliken, *Race Car Vehicle Dynamics* (SAE International):
    - Anti-Roll Bar roll coupling: $F_{\text{arb}} = K_{\text{arb}} (x_L - x_R)$ transferring load without altering symmetric heave stiffness.
    - Understeer gradient $K_{us}$ bicycle-model reference yaw rate: $\dot{\psi}_{\text{ref}} = \frac{v \tan\delta}{L(1 + K_{us} v^2)}$.
  - Thomas D. Gillespie, *Fundamentals of Vehicle Dynamics* (SAE International):
    - Wheel rotational dynamics: $I_w \dot{\omega} = T_{\text{drive}} - T_{\text{brake}} - F_x R_w - c_{\text{spin}}\omega$.
- **Official Roblox Creator Docs / API Reference:**
  - `RaycastResult.Material: Enum.Material` and `RaycastResult.Instance:GetAttribute("Wetness")` on `Workspace:Spherecast`.
  - `BasePart.AssemblyAngularVelocity: Vector3`: Roblox right-hand rule around `+Y` (`UpVector`) gives `+Y` angular velocity for **left** turns (`-X`); therefore chassis right-turn yaw rate is `-AssemblyAngularVelocity.Y`.
  - `Motor6D.C0`: visual wheel steering (`-steerAngleRad` about `Y`), camber (`-camberRad` about `Z` before `designC0.Rotation`), and spin (`spinSign * spinAngleRad` about local axle).
- **Existing Codebase Baseline:**
  - `docs/adr/0003-pacejka-tire-model-and-wheel-dynamics.md`
  - `docs/specs/basic-tires-powertrain.md`, `packages/physics/src/Suspension.luau`, `packages/physics/src/Tire.luau`, `packages/physics/src/Powertrain.luau`.

## 3. Mathematical Model & Exact Formulas (SI)
Local vehicle axes: Forward = `-Z` (`LookVector`), Right = `+X` (`RightVector`), Up = `+Y` (`UpVector`). Positive `steerAngleRad` = right turn (`+X`). Positive `camberRad` tilts wheel top toward `+X` (right).

### 3.1 Magic Formula & Combined Slip (`PacejkaTire.luau`)
Normalized Magic Formula curve for slip $x$:
$$P(x) = D \sin\Big(C \arctan\big(B x - E (B x - \arctan(B x))\big)\Big)$$
The solver clamps $C \in [0.1, 2]$ and $E \le 1$ so the Magic Formula term cannot reverse its
sign: with $x \ge 0$ and $E \le 1$ the argument $(1 - E) B x + E \arctan(B x)$ is non-negative, so
its $\arctan$ is below $\pi / 2$ and $C \le 2$ keeps $P(x) \ge 0$. This covers only the
slip-generated term: camber thrust $F_{\gamma}$ is added to the lateral force separately and can
point along the lateral slip.
Load-sensitive peak friction coefficient with reference load $F_{z0} > 0$:
$$s_{\text{load}} = \operatorname{clamp}\!\left(1 - k_{\text{load}} \frac{F_z - F_{z0}}{F_{z0}},\, s_{\min},\, s_{\max}\right), \qquad \mu_{\text{eff}} = \max\!\big(0.05,\, \mu_{\text{base}} \, D \, \mu_{\text{surf}} \, s_{\text{load}}\big)$$
Camber grip loss and lateral camber thrust (for wheel top-tilt angle $\gamma_{\text{rad}}$ clamped to $\pm 0.26\text{ rad}$):
$$g_{\gamma} = \operatorname{clamp}\!\left(1 - k_{\gamma,\text{loss}} \gamma^2,\, 0.75,\, 1.05\right), \qquad F_{\gamma} = F_z \mu_{\text{eff}} k_{\gamma,\text{thrust}} \operatorname{clamp}(\gamma, -0.26, 0.26)$$
Slip ratio and slip angle:
$$v_{\text{denom}} = \max(|v_{\text{long}}|,\, v_{\text{low}}), \qquad \kappa = \frac{\omega R - v_{\text{long}}}{v_{\text{denom}}}, \qquad \alpha = \arctan2\!\left(v_{\text{lat}},\, \max(|v_{\text{long}}|,\, v_{\text{low}})\right)$$
Combined normalized slip:
$$s_x = \frac{\kappa}{\kappa_{\text{opt}}}, \qquad s_y = \frac{\alpha}{\alpha_{\text{opt}}}, \qquad s = \sqrt{s_x^2 + s_y^2}$$
For $s > 10^{-6}$:
$$F_{\text{comb}} = F_z \, \mu_{\text{eff}} \, \frac{P(s \cdot \kappa_{\text{opt}})}{\max(D, 10^{-4})}, \qquad F_{x,\text{pac}} = F_{\text{comb}} \frac{s_x}{s}, \qquad F_{y,\text{pac}} = -F_{\text{comb}} \, g_{\gamma} \frac{s_y}{s} + F_{\gamma}$$
Smooth low-speed transition $t = \operatorname{clamp}(|v_{\text{long}}| / v_{\text{low}}, 0, 1)$, $w = t^2(3 - 2t)$:
$$F_x = (1 - w) F_{x,\text{low}} + w (F_{x,\text{pac}} + F_{\text{roll}}), \qquad F_y = (1 - w) F_{y,\text{visc}} + w F_{y,\text{pac}}$$
where $F_{x,\text{low}}$ uses energy-capped braking and rest micro-damping (`|vLong| < 0.25 m/s` when `drive == 0` and `brake <= 0`), and $F_{y,\text{visc}}$ uses exponential viscous damping. Both $(F_x, F_y)$ are capped by lateral energy conservation and the friction circle $\sqrt{F_x^2 + F_y^2} \le \mu_{\text{eff}} F_z$.

### 3.2 Semi-Implicit Wheel Rotational Inertia (`ω`)
The grounded wheel step below is replaced by
[the rate-consistent coupling spec](./tire-wheel-coupling.md) (ADR-0006).

To guarantee unconditional stability at `20 / 60 / 240 FPS` with wheel inertia $I_w > 0$, linearized tire slip-stiffness torque damping is:
$$K_\omega = \frac{B_{\text{long}} C_{\text{long}} \mu_{\text{eff}} F_z R^2}{\max(|v_{\text{long}}|,\, v_{\text{low}})}$$
Braking torque opposes $\omega$ when $|\omega| > 0.05$ (or `driveTorqueNm` when stationary), and the semi-implicit step is:
$$\omega_{n+1} = \omega_n + \frac{(T_{\text{drive}} - T_{\text{brake,signed}} - F_x R - c_{\text{spin}} \omega_n)\,\Delta t}{I_w + K_\omega \Delta t}$$
When $T_{\text{brake}} > 0$ and $T_{\text{drive}} = 0$, $\omega_{n+1}$ is clamped against crossing zero within a single step.

### 3.3 Anti-Roll Bars (ARB) & Dynamic Camber (`Suspension.luau`)
For left/right axle compressions $x_L, x_R$ (`m`) and axle ARB stiffness $K_{\text{arb}}$ (`N/m`):
$$F_{\text{arb}} = K_{\text{arb}} (x_L - x_R)$$
Added to left corner normal force ($+F_{\text{arb}}$) and subtracted from right corner normal force ($-F_{\text{arb}}$), clamped $\ge 0$ when grounded.
Dynamic camber (chassis `+X` top-tilt sign):
$$\gamma_{\text{deg}} = \gamma_{\text{static}} + k_{\text{gain}} (x - x_{\text{sag}}), \qquad \gamma_{\text{rad}} = \begin{cases} -\operatorname{rad}(\gamma_{\text{deg}}) & \text{if left wheel} \\ +\operatorname{rad}(\gamma_{\text{deg}}) & \text{if right wheel} \end{cases}$$

### 3.4 Forced Induction (`ForcedInduction.luau`) & Transmission Modes
- **Turbocharger:** target boost $\text{bar} = P_{\max} \cdot \text{clamp}(\frac{\text{RPM} - \text{RPM}_{\text{spool}}}{\text{RPM}_{\text{peak}} - \text{RPM}_{\text{spool}}}, 0, 1) \cdot \text{throttle}^2$, integrated exponentially with `spoolUpRate` and `spoolDownRate`. Torque multiplier $= 1 + \text{boostBar} \cdot \text{gainPerBar}$.
- **Supercharger:** instantaneous boost proportional to `RPM / redlineRpm`, less `parasiticLoss * (RPM / redlineRpm)^2`.
- **DCT Mode:** uses shorter `dctShiftDurationSec` and retains `dctTorqueRetention * wheelDriveTorqueNm` during shifts.

### 3.5 Driver Assists (`Assists.luau`)
- **ABS:** if corner `slipRatio < -absSlipThreshold` while braking, scale corner brake torque down to `[absMinBrakeScale, 1]`.
- **TCS:** if max driven `slipRatio > tcsSlipThreshold` while throttling, scale engine throttle down to `[tcsMinTorqueScale, 1]`.
- **Launch Control:** active in gear 1 below `launchMaxSpeedMs` with high throttle and `launchControlEnabled`, targeting `launchRpm` and modulating excess driven slip.
- **ESC:** bicycle-model target yaw rate $\dot{\psi}_{\text{ref}} = \frac{v \tan\delta}{L(1 + K_{us} v^2)}$ (`+` = right turn). When $|\dot{\psi} - \dot{\psi}_{\text{ref}}| > \dot{\psi}_{\text{thresh}}$ above `escMinSpeedMs`, apply outer-front brake (`FL` if $\dot{\psi}_{\text{err}} > 0$, `FR` if $< 0$) and scale throttle by `1 - escThrottleCut * severity`.

## 4. Expected Behavior & Edge Cases
- **0 km/h / Rest State:** Smooth low-speed blend (`w = 0` at `v = 0`) + rest micro-damping hold vehicle stationary (`< 0.5 m` drift over 1 s) and hold on `15°` slopes under brake.
- **Surface & Compound Differentiation:** Dry Asphalt > Wet Asphalt > Grass > Ice in acceleration/cornering grip; `OffRoad` outperforms `Slick` on `Mud` and `Sand`.
- **Multi-FPS Bounds (20 / 60 / 240 FPS):** Semi-implicit `ω`, exponential spool/RPM/damping, and fixed-timestep accumulation stay invariant (`<= 1e-4` spread in Lune).
- **Invalid / Missing Configs:** Zero/negative `dt`, mass, radius, inertia, or unknown surface strings gracefully fall back to safe defaults with zero `NaN`/`Inf`.

## 5. Verification Plan
1. **Static & Lune Unit Tests (`.\scripts\check.ps1`):**
   - StyLua, Selene, Umbilical sourcemap, Luau LSP (`standard` on `packages/physics/src`, `roblox` on all packages), `lune run packages/physics/tests/run.luau`, `lune run scripts/check-docs-sync.luau` (`<= 300` lines per module).
   - `SimcadePhysicsTests`: Pacejka curve, Kamm ellipse, Load Sensitivity, Dynamic Camber symmetry, ARB load transfer, `SurfaceMap` ordering, wheel `ω` rest/hill-hold/20-FPS brake/wheelspin, ForcedInduction/DCT, ABS/TCS/ESC/Launch, 20/60/240 FPS full 4-corner vehicle invariance, and 5,000-iteration hot-path benchmark (`p95 <= 0.05 ms`, `<= 128 KB` GC delta).
2. **Mandatory Roblox Studio Drive Test (Umbilical):**
   - Run headless `umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","Phase2ShapecastCheck","Phase3TirePowertrainCheck","Phase4SimcadeCheck","RestStability","StraightAcceleration","StepSteerLeftRight","BrakeAndReverse","SuspensionDrop","SuspensionBumps","SuspensionSlope","SurfaceGripComparison","ProfilerSanity"]}' --json`.
   - Capture final visual confirmation via Studio MCP `screen_capture`.
