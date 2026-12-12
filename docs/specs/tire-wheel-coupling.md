# Spec: Rate-consistent wheel and chassis tire coupling

- **Target Version:** `v0.8.2`
- **Status:** Draft
- **Owner:** OpenDriveLabs
- **Tracking:** [#49](https://github.com/OpenDriveLabs/OpenChassis/issues/49)

## 1. Goal & Scope

Make the grounded longitudinal tire solution of `PacejkaTire.solveCornerInto` give the
same result at 20 to 240 Hz. Two terms change. Lateral force, camber, load sensitivity,
the low-speed blend, the spin-transfer cap, the airborne path, `Tire.luau` (no wheel
state) and every tune value stay as they are. Existing DriveBench limits are not changed.

## 2. References & Sources

- Rolling resistance acts as a moment that retards wheel rotation, equivalent to a force
  opposing travel at the wheel centre:
  [NPTEL, Dynamics of Electric and Hybrid Vehicles, module 2 lecture 3](https://archive.nptel.ac.in/content/storage2/courses/108103009/module2/lec3/3.html)
  and [Rolling resistance, "Primary cause"](https://en.wikipedia.org/wiki/Rolling_resistance).
- [Backward Euler method](https://en.wikipedia.org/wiki/Backward_Euler_method): the update
  evaluates the right-hand side at the end of the step. §3.2 takes one linearised step of it.
- Code inspected: `packages/physics/src/PacejkaTire.luau`,
  `packages/core/src/Client/CornerTractionStep.luau`,
  [Phase 4 spec §3.1–3.2](./simcade-physics-depth.md), [ADR-0003](../adr/0003-pacejka-tire-model-and-wheel-dynamics.md).
- Measurements: [learnings note 0008](../learnings/0008-step-coast-frame-rate.md).

## 3. Mathematical Model (SI)

`F_x` is the friction-circle-limited longitudinal force of §3.1 of the Phase 4 spec,
`F_roll` its rolling term, `s <= 1` the friction-circle scale (`1` when unsaturated),
`R` the wheel radius, `I_w` the wheel inertia, `c` the spin damping, `ω` the wheel speed,
and `K = K_ω · w_pac` the slip-stiffness damping already used by the solver (`w_pac = 1`
with drive torque, otherwise the low-speed blend weight `w`).

### 3.1 Rolling resistance does not spin the wheel

Today `F_roll` is part of `F_x` and the wheel receives `-F_x R`. A resisting force
therefore accelerates the wheel, and the positive slip it builds cancels part of the drag.
The cancelled share depends on `Δt`.

`F_roll` stays a force on the chassis. The wheel reaction excludes it:

$$F_{\text{wheel}} = F_x - s\,F_{\text{roll}}$$

$$\omega_{n+1} = \omega_n + \frac{(T_{\text{drive}} - T_{\text{brake,signed}} - F_{\text{wheel}} R - c\,\omega_n)\,\Delta t}{I_w + (K + c)\,\Delta t}$$

In a steady free roll the slip force is then `-cω/R` and the chassis drag is
`|F_roll| + cω/R` at every rate.

### 3.2 The chassis receives the force the wheel was solved with

The wheel step is implicit in `ω`, but the chassis receives `F_x` evaluated at `ω_n`.
With `K Δt >> I_w` (low speed, long step) the two impulses differ, and the difference
depends on `Δt`. Apply the force at the end of the step, linearised about `ω_n`:

$$F_x' = F_x + \frac{K}{R}\,(\omega_{n+1} - \omega_n)$$

Substituting into §3.1 gives, algebraically,
`I_w (ω_{n+1} − ω_n) = Δt (T_drive − T_brake − (F_x' − s F_roll) R − c ω_{n+1})`,
so the wheel momentum change matches the impulse given to the chassis.

`F_x'` is evaluated before the two existing overrides of `ω_{n+1}` (brake zero-crossing
clamp and low-speed roll synchronisation); those stay as constraints on the wheel only.
It is then limited to the friction circle without changing `F_y`:

$$|F_x'| \le \sqrt{\max\big((\mu_{\text{eff}} F_z)^2 - F_y^2,\ 0\big)}$$

The returned `fxN`, `impulseLongNs` and `gripUtilization` use the limited `F_x'`.
When `K = 0` (rest), `F_x' = F_x`.

## 4. Expected Behavior & Edge Cases

- **Behaviour change:** free rolling now loses the full rolling resistance. Before, most
  of it was cancelled, so cars coast a shorter distance than in `v0.8.1`.
- **0 km/h / rest:** `K` is zero with no drive torque, so rest damping and hill hold are
  unchanged.
- **Grip limit:** when the circle limits `F_x'`, the momentum identity does not hold and
  the wheel spins or locks as it does today.
- **Multi-FPS:** for the fixed-load replay of §5, the speed reached after 3 s differs by
  at most 0.2 km/h between 20, 60, 120 and 240 Hz. Below about 2 km/h the low-speed
  synchronisation remains rate dependent (up to 0.3 km/h measured) and is out of scope.
- **Invalid input:** the existing `dt <= 0`, `radius <= 0` and ungrounded returns are
  unchanged.

## 5. Verification Plan

1. **Lune** (`packages/physics/tests/TireRateTests.luau`), one corner of the Default
   Simcade tune, 3 530 N, 360 kg, 0.32 m, dry Concrete rolling scale, wheel starting at
   rolling speed, at 20, 60, 120 and 240 Hz:

   | Case | Start (km/h) | Drive / brake (N·m) | 3 s speed spread before | Prototype | Limit |
   |---|---:|---:|---:|---:|---:|
   | Coast | 6 | 0 / 0 | 1.09 | 0.05 | 0.2 |
   | Engine braking | 6 | -20 / 0 | 0.56 | 0.12 | 0.2 |
   | Brake | 6 | 0 / 10 | 0.63 | 0.09 | 0.2 |
   | Drive | 30 | 150 / 0 | 5.68 | 0.01 | 0.2 |

   Also assert that the mean free-rolling drag over seconds 3–5 at 6 km/h is within 1 N
   across rates and no smaller than `|F_roll|`, and that for one unsaturated step the
   wheel momentum identity of §3.2 holds within `1e-6` relative.
2. All existing Lune tests stay green (the prototype passed 70 of 70).
3. **DriveBench:** the full `scripts/drivebench.ps1` suite with unchanged limits, and
   `-Show -Scenarios ObstacleStepCoastMultiFps` on a host that qualifies the 120 FPS
   reference. Report entry and exit speeds per rate.
