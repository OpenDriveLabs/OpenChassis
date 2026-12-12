# Spec: Rate-consistent wheel and chassis tire coupling

- **Target Version:** `v0.8.2`
- **Status:** Draft
- **Owner:** OpenDriveLabs
- **Tracking:** [#49](https://github.com/OpenDriveLabs/OpenChassis/issues/49)
- **Decision:** [ADR-0006](../adr/0006-backward-euler-wheel-tire-coupling.md)

## 1. Goal & Scope

Make the grounded tire solution of `PacejkaTire.solveCornerInto` give the same result at
20 to 240 Hz. The wheel step becomes a backward Euler solve whose contact force is the
force the chassis receives, and rolling resistance no longer spins the wheel. The solve
moves to a new pure module, `packages/physics/src/TireContact.luau`.

Unchanged: the Magic Formula, load sensitivity, camber, the low-speed blends, braking and
rest damping terms, the lateral energy cap, the airborne path, `Tire.luau` (no wheel
state), the solver's input and output records, and every tune value. Existing DriveBench
limits are not changed.

## 2. References & Sources

- Rolling resistance acts as a moment that retards wheel rotation, equivalent to a force
  opposing travel at the wheel centre:
  [NPTEL, Dynamics of Electric and Hybrid Vehicles, module 2 lecture 3](https://archive.nptel.ac.in/content/storage2/courses/108103009/module2/lec3/3.html)
  and [Rolling resistance, "Primary cause"](https://en.wikipedia.org/wiki/Rolling_resistance).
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

`Δt` step (s), `ω_0` wheel speed at the start and `ω` at the end of the step (rad/s),
`R` wheel radius (m), `I_w` wheel inertia (kg·m²), `c` spin damping (N·m·s),
`T_d` drive torque, `T_b >= 0` brake torque (N·m), `m_c` corner mass (kg),
`Δt_cap = max(Δt, 1/60)`.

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

### 3.2 Wheel step

$$r(\omega, T) = I_w (\omega - \omega_0) - \Delta t\,\big(T_d - T - F_w(\omega)\,R - c\,\omega\big) = 0$$

The brake is a Coulomb torque:

- if `T_b > 0` and `|r(0, 0)| <= T_b Δt`, the brake holds: `ω = 0`;
- otherwise, with `T_b > 0`, `σ = 1` when `r(0, 0) < 0`, else `σ = -1`; the brake torque
  is `σ T_b` and `ω` has the sign of `σ` or is zero.

**Branch selection.** The slip curve falls past its peak, so a long step can admit more
than one root. The solver takes the first one met going from the previous wheel speed, so
every step length follows the same branch:

1. Start at `ω_0` clamped to `±250` (at `0` if the brake is on and `ω_0` is not on the
   side `σ`). If `|r| <= 1e-5` there, stop.
2. Walk in the direction that reduces `r`, probing in order the speeds
   `v_long / R + k κ_opt v_denom / R`, `k` in `{-4, -2, -1, -0.5, 0, 0.5, 1, 2, 4}`, that
   lie ahead of the current point and before the bound (`±250`, or `0` when walking
   against `σ`). The first sign change brackets the root.
3. With no sign change up to the bound, probe the bound; if `r` still does not change
   sign, `ω` is the bound.
4. Illinois regula falsi inside the bracket until `|r| <= 1e-5` or 24 iterations; on
   exhaustion the last iterate is used.

The low-speed roll synchronisation and rest snap then apply to `ω` as today, **except
when the brake holds the wheel** (`T_b > 0` and solved `ω = 0`), which stays at zero.

### 3.3 Outputs and state

`fxN`, `fyN`, the impulses, `gripUtilization` (magnitude before friction scaling over
`μ_eff F_z`) and `slipRatio` are all evaluated at the solved `ω`, so assists see the slip
that produced the force. `wheelOmegaNextRadSec` is `ω` after synchronisation.

The solver runs on one preallocated contact record; a call allocates nothing.

## 4. Expected Behavior & Edge Cases

- **Behaviour change (free rolling):** the full rolling resistance now decelerates the
  car. Most of it was cancelled before, so cars coast a shorter distance than in `v0.8.1`.
  With the Default tune on dry Concrete the fixed-load coast approaches
  `v(t) = v_0 − |F_roll| t / (m_c + I_w/R²)` plus spin damping.
- **0 km/h / rest and hill hold:** with no torque, `w = 0` at rest, so the force is the
  rest damping term as today and the wheel does not react to it.
- **Energy:** a passive step (no drive, no brake) does not add chassis plus wheel kinetic
  energy.
- **Hard braking:** the chassis never reverses within a step, also with a small
  co-directional drive torque. A held wheel stays at zero.
- **Saturation:** wheelspin and lockup use the same bounded force for wheel and chassis.
- **Low speed:** ABS is active only above 2 m/s, so the larger slip of a held wheel below
  that does not change it.
- **Multi-FPS (20 / 60 / 120 / 240 Hz):** see the limits in §5. Single-step slip from the
  same state still differs with `Δt`, as any first-order integrator does.
- **Invalid input:** the existing `dt <= 0`, `radius <= 0` and ungrounded returns are
  unchanged. An out-of-range `ω_0` is clamped before solving.
- **Cost:** a few force evaluations per wheel per step. The existing hot-path budget
  (`Simcade4CornerStep` p95 <= 0.05 ms, GC <= 128 KB) must still pass; the prototype
  measured p95 0.015–0.022 ms and 0 KB.

## 5. Verification Plan

### 5.1 Lune (`packages/physics/tests/TireRateTests.luau`)

One corner of the Default Simcade tune, 3 530 N, 360 kg, 0.32 m, surface scales from
`SurfaceMap.resolve("Concrete", 0, "Sport")` (grip 0.9792, stiffness 0.9996, rolling
1.05), wheel starting at rolling speed, at 20, 60, 120 and 240 Hz. Speed after 3 s (1 s
for the lockup); spread is the largest minus the smallest across rates.

| Case | Start (km/h) | Drive / brake (N·m) | Spread in `v0.8.1` | Prototype | Limit |
|---|---:|---:|---:|---:|---:|
| Coast | 6 | 0 / 0 | 1.09 | 0.001 | 0.05 |
| Low-speed coast | 2 | 0 / 0 | 1.07 | 0.004 | 0.05 |
| Engine braking | 6 | 0 / 5.4 | 0.84 | 0.002 | 0.05 |
| Engine braking | 6 | 0 / 20 | 0.29 | 0.005 | 0.05 |
| Brake | 30 | 0 / 400 | 16.2 | 0.000 | 0.05 |
| Lockup | 50 | 0 / 1885 | 11.3 | 0.29 | 0.5 |
| Drive | 30 | 150 / 0 | 5.68 | 0.007 | 0.05 |
| Wheelspin | 20 | 2000 / 0 | 22.9 | 0.42 | 0.7 |

Also assert, each in both travel directions:

- absolute anchors at every rate, so a uniform error cannot pass the spread check: the
  6 km/h coast ends at 4.29 ± 0.05 km/h, the 5.4 N·m case at 3.81 ± 0.05 km/h and the
  20 N·m case at 2.51 ± 0.05 km/h;
- launch near breakaway: 1 220 N·m from rest for 0.5 s ends within 0.15 km/h across rates;
- hard stop: from ±0.1 and ±0.5 m/s with 1 885 N·m, alone and with 0.1 N·m of
  co-directional drive, one step never changes the sign of the speed;
- held wheel: 1 m/s, `ω_0 = 0`, 1 885 N·m returns `ω = 0` and slip `∓0.5`;
- passive energy: one step from 0.24 m/s rolling does not increase
  `m_c v²/2 + I_w ω²/2`;
- saturation: 1 m/s forward, 1.2 m/s lateral, 800 N·m of brake gives
  `gripUtilization > 1`, a force inside the friction circle, and
  `I_w (ω − ω_0) = Δt (−σ T_b − F_w R − c ω)` within `1e-4` kg·m²·rad/s;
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
