# ADR-0006: Backward Euler Wheel–Tire Coupling

- **Status:** Proposed
- **Date:** 2026-12-12
- **Deciders:** OpenDriveLabs
- **Amends:** [ADR-0003](./0003-pacejka-tire-model-and-wheel-dynamics.md), decision 7

## Context

The wheel was stepped semi-implicitly with a small-slip stiffness, while the chassis
received the force from the start of the step, and rolling resistance entered the wheel
torque with the sign that spins the wheel up. Coasting, braking and acceleration all
depended on the frame rate ([#49](https://github.com/OpenDriveLabs/OpenChassis/issues/49)).

## Decision

1. Run the grounded tire in fixed substeps of at most 1/120 s (1/240 s when the drive or
   brake torque nears the friction limit) inside the corner solver,
   advancing its local contact velocity with the tire force and the external (gravity)
   acceleration, so 20 to 120 Hz run the same computation.
2. Solve each substep with backward Euler: find the wheel speed at which the torque balance
   holds for the contact force at that speed, and give the chassis that same force.
   Friction and stopping bounds are part of the force function.
3. Treat the brake as a Coulomb torque that can hold the wheel at zero.
4. Apply rolling resistance and rest damping to the chassis only; the wheel reacts to slip
   and brake forces.

Alternatives rejected, each tried as a prototype:

- One linearised force correction per frame: collapses toward zero force in wheelspin.
- One backward Euler solve per frame: several roots at long steps, so the branch and the
  brake hold depended on the frame rate.
- Substeps of the previous semi-implicit step: rate independent, but the chassis received
  more impulse than the wheel lost.

Formulas and limits: [spec](../specs/tire-wheel-coupling.md).

## Consequences

### Positive

- Same coasting, braking and drive behaviour from 20 to 240 Hz.
- Assists read a slip ratio that matches the applied force.

### Negative / Trade-offs

- Several substeps and force evaluations per wheel per frame instead of one.
- Cars coast a shorter distance: the full rolling resistance now acts.

### Compliance & Verification

- `packages/physics/tests/TireRateTests.luau` and the existing hot-path budget.
