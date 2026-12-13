# Learning-0009: Separate controller frames from rigid body worldsteps

- **Date** 2026-12-13
- **Subsystem** `packages/physics/tests/sim` on the v0.8.0 baseline

## Symptom

In the first [vehicle simulator](../specs/vehicle-sim.md), the Default car reached
69.23 km/h after 3 s at 20 Hz and 80.95 km/h at 240 Hz. Braking after a 2 s
launch produced different stopping distances. The car also crept on a 15° grade.

## Diagnosis

The first fixture integrated pose once per controller frame. At 20 Hz this used
one 50 ms update where [runtime cadence §3.5](../specs/wheel-contact-edge-force.md)
calls for twelve worldsteps with forces held. Correcting the cadence changed
the 20 Hz launch to 61.48 km/h. Two controls separate the remaining findings.

- [#66](https://github.com/OpenDriveLabs/OpenChassis/issues/66) persists even
  with the body reset to static ride before each frame while retaining forward
  speed, wheel and powertrain state. Front-left slip reaches 3 at 0.5 s and
  speed reaches 67.33 km/h at 3 s versus 81.53–82.57 km/h at higher rates.
  A common 50 km/h brake entry brings stopping distance spread down from
  4.96 m to 0.61 m. The launch feedback path needs further investigation.
- [#65](https://github.com/OpenDriveLabs/OpenChassis/issues/65) reproduces in
  `PacejkaTire.solveCorner` alone. At 1,885 and 3,770 N·m the wheel stays locked
  but the contact creeps downhill at 0.152186 km/h. The brake predictor and
  stopping cap use current speed before the gravity update
  (`PacejkaTire.luau:146,194–203,220,249`, `TireContact.luau:80–88`).
  Rest damping is off while braking. The cap balances gravity at a speed
  of approximately g sin(15°) / 60 = 0.04227 m/s. The flat control stays still.

## Guardrail

Compare position and orientation under a constant off-centre force at every
rate against twelve individual worldsteps. Keep the launch, matched brake
entry and grade checks separate. Only the tracked failures are expected.
