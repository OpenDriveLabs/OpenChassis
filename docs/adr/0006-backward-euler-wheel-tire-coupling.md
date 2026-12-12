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

1. Solve each grounded wheel with backward Euler: find the end-of-step wheel speed at
   which the torque balance holds for the contact force at that speed, and give the
   chassis that same force. Friction and stopping bounds are part of the force function.
2. Treat the brake as a Coulomb torque that can hold the wheel at zero.
3. Apply rolling resistance and rest damping to the chassis only; the wheel reacts to slip
   and brake forces.
4. When a step admits several roots, take the first one going from the previous wheel speed.

Alternatives rejected: linearising the force about the old state (collapses toward zero
force in wheelspin and needs separate bounds for wheel and chassis), and sub-stepping the
tire (cost grows with step length and only shrinks the error).

Formulas and limits: [spec](../specs/tire-wheel-coupling.md).

## Consequences

### Positive

- Same coasting, braking and drive behaviour from 20 to 240 Hz.
- Assists read a slip ratio that matches the applied force.

### Negative / Trade-offs

- Several force evaluations per wheel per step instead of one.
- Cars coast a shorter distance: the full rolling resistance now acts.

### Compliance & Verification

- `packages/physics/tests/TireRateTests.luau` and the existing hot-path budget.
