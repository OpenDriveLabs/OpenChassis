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

`F_x(ω), F_y(ω), F_roll(ω)` are evaluated in this order:

1. Slip ratio, combined slip, `F_x,pac`, `F_y,pac` from Phase 4 §3.1 with the given `ω`.
2. `F_x = (1 - w_x) F_x,low + w_x (F_x,pac + F_roll)` with `w_x = 1` when `T_d != 0` and
   the blend weight `w` otherwise; `F_y = (1 - w) F_y,visc + w F_y,pac`, then the existing
   lateral energy cap.
3. **Stopping bound (new):** when `T_d = 0` and `F_x v_long < 0`,
   `|F_x| <= m_c |v_long| / Δt_cap`. The tire can stop the contact but not reverse it.
4. Friction circle: when `sqrt(F_x² + F_y²) > μ_eff F_z`, scale `F_x`, `F_y` and `F_roll`
   by the same factor.

The spin-transfer cap on free-rolling slip force is removed: it depended on `Δt`, and the
implicit balance below already limits the slip impulse to the wheel's momentum change.

### 3.2 Wheel step

Rolling resistance stays in the chassis force and is excluded from the wheel reaction.
Solve for `ω`:

$$r(\omega, T) = I_w (\omega - \omega_0) - \Delta t\,\big(T_d - T - (F_x(\omega) - F_{\text{roll}}(\omega))\,R - c\,\omega\big) = 0$$

The brake is a Coulomb torque:

- if `|r(0, 0)| <= T_b Δt`, the brake holds: `ω = 0`;
- otherwise `σ = 1` when `r(0, 0) < 0`, else `σ = -1`, and `ω` is the root of
  `r(ω, σ T_b)` with the sign of `σ`, bounded to `|ω| <= 250`.

Root finding: bracket `[0, 250σ]`, narrowed by one probe at the rolling speed
`v_long / R` (or at `ω_0`), then Illinois regula falsi until `|r| <= 1e-5` or 24
iterations. The slip curve falls slightly past its peak, so a long step at low speed can
admit more than one root; the method returns one inside the bracket.

The low-speed roll synchronisation and rest snap then apply to `ω` as today.

### 3.3 Outputs

`fxN`, `fyN` and the impulses are the force of §3.1 at the solved `ω` (before
synchronisation). `gripUtilization` keeps its meaning (magnitude before friction scaling
over `μ_eff F_z`), evaluated at that `ω`. `slipRatio` uses the final `ω`.

Before synchronisation and unless `ω` is held at zero or at the bound, the step satisfies
`I_w Δω = Δt (T_d − σT_b − (F_x − F_roll) R − c ω)`: the wheel reacts to exactly the force
the chassis received, saturated or not.

## 4. Expected Behavior & Edge Cases

- **Behaviour change (free rolling):** the full rolling resistance now decelerates the
  car. Most of it was cancelled before, so cars coast a shorter distance than in `v0.8.1`.
  With the Default tune on dry Concrete the fixed-load coast approaches
  `v(t) = v_0 − |F_roll| t / (m_c + I_w/R²)` plus spin damping.
- **0 km/h / rest and hill hold:** with no torque, `w = 0` at rest, so the force is the
  rest damping term as today.
- **Hard braking:** the chassis never reverses within a step. A locked wheel stays at
  `ω = 0` while the brake torque exceeds the tire reaction.
- **Saturation:** wheelspin and lockup use the same bounded force for wheel and chassis.
  Assists therefore see a slip ratio consistent with the applied force.
- **Multi-FPS (20 / 60 / 120 / 240 Hz):** see the limits in §5. Single-step slip from the
  same state still differs with `Δt`, as any first-order integrator does.
- **Invalid input:** the existing `dt <= 0`, `radius <= 0` and ungrounded returns are
  unchanged.
- **Cost:** a few force evaluations per wheel per step. The existing hot-path budget
  (`Simcade4CornerStep` p95 <= 0.05 ms) must still pass; the prototype measured 0.035 ms.

## 5. Verification Plan

### 5.1 Lune (`packages/physics/tests/TireRateTests.luau`)

One corner of the Default Simcade tune, 3 530 N, 360 kg, 0.32 m, dry Concrete rolling
scale 1.05, wheel starting at rolling speed, at 20, 60, 120 and 240 Hz. Speed after 3 s
(1 s for the lockup); spread is the largest minus the smallest across rates.

| Case | Start (km/h) | Drive / brake (N·m) | Spread in `v0.8.1` | Prototype | Limit |
|---|---:|---:|---:|---:|---:|
| Coast | 6 | 0 / 0 | 1.09 | 0.001 | 0.05 |
| Low-speed coast | 2 | 0 / 0 | 1.07 | 0.004 | 0.05 |
| Engine braking | 6 | 0 / 5.4 | 0.84 | 0.002 | 0.05 |
| Engine braking | 6 | 0 / 20 | 0.29 | 0.005 | 0.05 |
| Brake | 30 | 0 / 400 | 16.2 | 0.000 | 0.05 |
| Lockup | 50 | 0 / 1885 | 11.3 | 0.30 | 0.5 |
| Drive | 30 | 150 / 0 | 5.68 | 0.008 | 0.05 |
| Wheelspin | 20 | 2000 / 0 | 22.9 | 0.45 | 0.7 |

Also assert:

- absolute anchors at every rate, so a uniform error cannot pass the spread check: the
  6 km/h coast ends at 4.29 ± 0.05 km/h and the 5.4 N·m case at 3.81 ± 0.05 km/h;
- hard stop: from ±0.1 and ±0.5 m/s with 1 885 N·m, one step never changes the sign of
  the speed;
- combined slip (8 m/s forward, 1.21 m/s lateral, 800 N·m brake, and the same with
  2 000 N·m drive): the force is inside the friction circle and the wheel momentum
  identity of §3.3 holds within `1e-4` kg·m²·rad/s.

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
