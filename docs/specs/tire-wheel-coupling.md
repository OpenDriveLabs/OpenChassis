# Spec: Rate-consistent wheel and chassis tire coupling

- **Target Version:** `v0.8.2`
- **Status:** Draft
- **Owner:** OpenDriveLabs
- **Tracking:** [#49](https://github.com/OpenDriveLabs/OpenChassis/issues/49)
- **Decision:** [ADR-0006](../adr/0006-backward-euler-wheel-tire-coupling.md)

## 1. Goal & Scope

Make the grounded tire solution of `PacejkaTire.solveCornerInto` give the same result at
20 to 240 Hz. The solver runs in fixed substeps of at most 1/240 s, each substep is a
backward Euler wheel solve whose contact force is the force the chassis receives, and
rolling resistance no longer spins the wheel. Force evaluation and the wheel solve move to
a new pure module, `packages/physics/src/TireContact.luau`.

Unchanged: the Magic Formula, load sensitivity, camber, the low-speed blends, braking and
rest damping terms, the lateral energy cap, the airborne path, `Tire.luau` (no wheel
state), the solver's input and output records, and every tune value. Existing DriveBench
limits are not changed.

## 2. References & Sources

- Rolling resistance acts as a moment that retards wheel rotation, equivalent to a force
  opposing travel at the wheel centre:
  [NPTEL, Dynamics of Electric and Hybrid Vehicles, module 2 lecture 3](https://archive.nptel.ac.in/content/storage2/courses/108103009/module2/lec3/3.html)
  and [Rolling resistance, "Primary cause"](https://en.wikipedia.org/wiki/Rolling_resistance).
- Fixed-timestep integration as the project rule for frame-rate independence:
  [ADR-0002](../adr/0002-shapecast-suspension-and-fps-invariance.md) and
  [Fix Your Timestep](https://gafferongames.com/post/fix_your_timestep/).
- [Backward Euler method](https://en.wikipedia.org/wiki/Backward_Euler_method#Description):
  the right-hand side is evaluated at the end of the step, giving an algebraic equation
  that is solved by root finding.
- [Regula falsi, "The Illinois algorithm"](https://en.wikipedia.org/wiki/Regula_falsi#The_Illinois_algorithm):
  bracketed root finding that halves the retained end value to keep superlinear convergence.
- Code inspected: `packages/physics/src/PacejkaTire.luau`,
  `packages/core/src/Client/CornerTractionStep.luau` (engine braking arrives as
  `brakeTorqueNm`), `packages/physics/src/Assists.luau` (reads `slipRatio`),
  [Phase 4 spec §3.1–3.2](./simcade-physics-depth.md),
  [ADR-0003](../adr/0003-pacejka-tire-model-and-wheel-dynamics.md).
- Measurements: [learnings note 0008](../learnings/0008-step-coast-frame-rate.md).

## 3. Mathematical Model (SI)

`Δt` frame step (s), `n` substep count, `h` substep (s), `ω_0` wheel speed at the start and
`ω` at the end of a substep (rad/s), `R` wheel radius (m), `I_w` wheel inertia (kg·m²),
`c` spin damping (N·m·s), `T_d` drive torque, `T_b >= 0` brake torque (N·m), `m_c` corner
mass (kg), `h_cap = max(h, 1/60)`.

### 3.0 Substeps (grounded tire only)

$$n = \operatorname{clamp}(\lceil 240\,\Delta t - 10^{-6} \rceil,\ 1,\ 240), \qquad h = \Delta t / n$$

Each substep evaluates §3.1–3.2 with `h` and the current local contact velocities, then
advances them with the force it produced:

$$v_{\text{long}} \leftarrow v_{\text{long}} + F_x h / m_c, \qquad v_{\text{lat}} \leftarrow v_{\text{lat}} + F_y h / m_c$$

and carries the synchronised `ω` into the next substep. Normal load, torques, surface and
camber are held over the frame. Wherever this spec or Phase 4 §3.1 computes `Δt_cap` or
uses `Δt` inside the grounded solve, read `h_cap` or `h`.

Frames of 1/240, 1/120, 1/60 and 1/20 s therefore run the same substeps. Other frame
lengths use an `h` between 1/480 and 1/240 s.

### 3.1 Contact force as a function of wheel speed

`F_x(ω), F_y(ω)` and the wheel reaction force `F_w(ω)` are evaluated in this order:

1. Slip ratio, combined slip, `F_x,pac`, `F_y,pac` from Phase 4 §3.1 with the given `ω`.
   The slip terms are skipped only when the combined slip is `<= 1e-12`, so the force is
   continuous through zero slip.
2. `F_x = (1 - w_x) F_x,low + w_x (F_x,pac + F_roll)` with `w_x = 1` when
   `|T_d| > 1e-4` and the blend weight `w` otherwise (`T_d` below that threshold counts
   as zero in every rule here); `F_y = (1 - w) F_y,visc + w F_y,pac`, then the existing
   lateral energy cap.
3. `F_w = w_x F_x,pac + (1 - w_x) F_x,brake`, where `F_x,brake` is the low-speed brake
   term of `F_x,low`. Rolling resistance and rest damping act on the chassis only: the
   wheel never reacts to them.
4. **Stopping bound (new):** unless `T_d v_long < 0` and `|T_d| > T_b` (drive really
   working against the motion), when `F_x v_long < 0`, `|F_x| <= m_c |v_long| / Δt_cap`.
   `F_w` is scaled by the same factor. The tire can stop the contact but not reverse it.
5. Friction circle: when `sqrt(F_x² + F_y²) > μ_eff F_z`, scale `F_x`, `F_y` and `F_w`
   by the same factor.

The spin-transfer cap on free-rolling slip force is removed: it depended on `Δt`, and the
implicit balance below already limits the slip impulse to the wheel's momentum change.

### 3.2 Wheel solve (per substep)

$$r(\omega, T) = I_w (\omega - \omega_0) - h\,\big(T_d - T - F_w(\omega)\,R - c\,\omega\big) = 0$$

The brake is a Coulomb torque:

- if `T_b > 0` and `|r(0, 0)| <= T_b h`, the brake holds: `ω = 0`;
- otherwise, with `T_b > 0`, `σ = 1` when `r(0, 0) < 0`, else `σ = -1`; the brake torque
  is `σ T_b` and `ω` has the sign of `σ` or is zero.

Root finding:

1. Start at `ω_0` clamped to `±250` (at `0` if the brake is on and `ω_0` is not on the
   side `σ`). If `|r| <= 1e-5` there, stop.
2. Walk toward decreasing `|r|`, with the bound `±250`, or `0` when walking against `σ`.
3. Narrow the bracket with two guesses, each used only if it lies between the current
   point and the bound: the step linearised with the small-slip stiffness
   `K = w_x B C (μ_eff F_z) R² / v_denom`, `ω_g = ω_start − r / (I_w + (K + c) h)`, then
   the rolling speed `v_long / R`.
4. With no sign change up to the bound, `ω` is the bound.
5. Illinois regula falsi inside the bracket until `|r| <= 1e-5` or 24 iterations; on
   exhaustion the last iterate is used.

Past the slip peak `r` need not be monotonic at high load and very low speed, so more than
one root can exist. The method takes one inside the bracket. Because `h` does not depend on
the frame rate, the choice is the same at every rate.

The low-speed roll synchronisation and rest snap then apply to `ω` once per substep as
today, **except when the brake holds the wheel** (`T_b > 0` and solved `ω = 0`).

### 3.3 Outputs and state

`impulseLongNs` and `impulseLatNs` are the sums over the substeps; `fxN` and `fyN` are
those sums divided by `Δt`. `slipRatio` and `gripUtilization` come from the last substep,
at its solved `ω`, so assists see the newest slip. `wheelOmegaNextRadSec` is the last
synchronised `ω`.

A call allocates nothing. Terms that do not change between substeps are computed once per
call.

## 4. Expected Behavior & Edge Cases

- **Behaviour change (free rolling):** the full rolling resistance now decelerates the
  car. Most of it was cancelled before, so cars coast a shorter distance than in `v0.8.1`.
  With the Default tune on dry Concrete the fixed-load coast approaches
  `v(t) = v_0 − |F_roll| t / (m_c + I_w/R²)` plus spin damping.
- **0 km/h / rest and hill hold:** with no torque, `w = 0` at rest, so the force is the
  rest damping term as today and the wheel does not react to it.
- **Energy:** over a 1/60 or 1/20 s frame a passive wheel (no drive, no brake) does not
  gain chassis plus wheel kinetic energy from a rolling or near-rolling start. A single
  1/240 s substep can gain up to 0.01 J through the existing kinematic synchronisation.
- **Hard braking:** the chassis never reverses, also with a small co-directional drive
  torque. A held wheel stays at zero.
- **Saturation:** wheelspin and lockup use the same bounded force for wheel and chassis.
- **Low speed:** ABS is active only above 2 m/s, so the larger slip of a held wheel below
  that does not change it.
- **Multi-FPS (20 / 60 / 120 / 240 Hz):** identical contact velocity and wheel speed for
  a single corner under constant inputs. The chassis integrates position once per frame,
  so travelled distance still differs slightly.
- **Invalid input:** the existing `dt <= 0`, `radius <= 0` and ungrounded returns are
  unchanged. An out-of-range `ω_0` is clamped before solving. A 1 s frame runs 240
  substeps.
- **Cost:** `n` substeps per wheel per frame, 4 at 60 Hz. The existing hot-path budget
  (`Simcade4CornerStep` p95 <= 0.05 ms, GC <= 128 KB) must pass. The unoptimised
  prototype measured p95 0.042–0.048 ms and 0 KB.

## 5. Verification Plan

### 5.1 Lune (`packages/physics/tests/TireRateTests.luau`)

One corner of the Default Simcade tune, 3 530 N, 360 kg, 0.32 m, surface scales from
`SurfaceMap.resolve("Concrete", 0, "Sport")` (grip 0.9792, stiffness 0.9996, rolling
1.05), wheel starting at rolling speed, at 20, 60, 120 and 240 Hz. Speed after 3 s (1 s
for the lockup); spread is the largest minus the smallest across rates.

| Case | Start (km/h) | Drive / brake (N·m) | Spread in `v0.8.1` | Prototype speed (km/h) | Prototype spread | Limit |
|---|---:|---:|---:|---:|---:|---:|
| Coast | 6 | 0 / 0 | 1.09 | 4.292 | 0.000 | 0.02 |
| Low-speed coast | 2 | 0 / 0 | 1.07 | 0.029 | 0.000 | 0.02 |
| Engine braking | 6 | 0 / 5.4 | 0.84 | 3.810 | 0.000 | 0.02 |
| Engine braking | 6 | 0 / 20 | 0.29 | 2.509 | 0.000 | 0.02 |
| Brake | 30 | 0 / 400 | 16.2 | 0.000 | 0.000 | 0.02 |
| Lockup | 50 | 0 / 1885 | 11.3 | 18.835 | 0.000 | 0.02 |
| Drive | 30 | 150 / 0 | 5.68 | 41.231 | 0.000 | 0.02 |
| Wheelspin | 20 | 2000 / 0 | 22.9 | 93.842 | 0.000 | 0.02 |

The speed column is asserted at ± 0.05 km/h at every rate, so a uniform error cannot pass
the spread check. Also assert, each in both travel directions:

- 2 m/s rolling with 1 330 N·m of drive for 0.5 s ends at 26.79 ± 0.05 km/h;
- 2 m/s rolling with 1 200 N·m of brake for 0.5 s stops;
- launch from rest with 1 220 N·m for 0.5 s ends at 18.03 ± 0.05 km/h;
- hard stop: from ±0.1 and ±0.5 m/s with 1 885 N·m, alone and with 0.1 N·m of
  co-directional drive, one call never changes the sign of the speed;
- held wheel: 1 m/s, `ω_0 = 0`, 1 885 N·m returns `ω = 0` and an opposing slip ratio;
- passive energy over one 1/60 and one 1/20 s call: from 0.24 m/s rolling at 3 530 N, and
  from 0.25 m/s with `ω_0 = 0.4` at 400 N;
- saturation: 1 m/s forward, 1.2 m/s lateral, 800 N·m of brake gives
  `gripUtilization > 1` and a force inside the friction circle;
- `TireContact` directly: the solved `ω` satisfies `|r| <= 1e-4` in that saturated case
  and in a wheelspin case;
- `ω_0 = 300` returns a speed within `±250`.

### 5.2 Existing tests

All stay green; the prototype passed 70 of 70, including the hot-path budgets.

### 5.3 DriveBench

The full `scripts/drivebench.ps1` suite with unchanged limits, checking `BrakeAndSteer`,
`BrakeAndReverse`, `StraightAcceleration` and `SurfaceGripComparison` first, then
`-Show -Scenarios ObstacleStepCoastMultiFps` on a host that qualifies the 120 FPS
reference, requiring a usable reference and an actual exit-speed comparison.

**Known risk:** in the flat fixed-load replay with engine braking (5.4 N·m per corner),
8 s from 6 km/h covers 6.94–6.98 m (`v0.8.1`: 8.7–11.6 m), and the obstacle coast
requires a 7 m crossing. The replay has no load transfer or step, so it does not predict
the result. If the run loses the crossing, stop and amend
[the wheel-contact specification, §5.4](./wheel-contact-edge-force.md) in a reviewed
change before touching the scenario.
