# Learning-0004: Neither the Edge Normal nor the Strut Axis Is a Safe Suspension Force Direction

- **Date:** 2026-12-09
- **Version:** `v0.8.0` -> `v0.8.1`
- **Subsystem:** `packages/physics` | `packages/core`

## Symptom
The suspension force direction has been changed three times, and each choice brought back an
obstacle "boost":
- **`v0.5.2`, hit normal.** Coasting over curbs gained speed ([Learning-0001](./0001-shapecast-collision-and-handover.md)
  root cause 4).
- **`v0.5.2` fix, chassis `UpVector` (strut axis).** Obstacle launches followed. `v0.5.3` replaced
  it with "the hit normal if its world `Y >= 0.85`, else world up".
- **`v0.8.0`, issue #29.** Near an edge, the `Y >= 0.85` gate still let the edge-to-centre normal
  through. That is up to 32° of tilt, about 0.47·|F| horizontal at 0.16 m from a 0.20 m step.
  The car was pushed off edges at rest and surged over obstacles.

The first spec for #29 (rev. 2) went back to the strut axis. Its own Lune energy test failed.

## Root Cause
- **Edge normal.** A sphere touching a corner reports the vector from the corner to its centre.
  A force along it has a horizontal part whenever the wheel is next to an edge, even at rest.
  The pitch-plane harness shows a resting car drifting 2.5 m off a 0.20 m step.
- **Strut axis.** The chassis pitches whenever one axle climbs. The strut force $F_z\hat u$ then
  has a horizontal part $F_z\sin\theta$. Because $\theta$ oscillates with the pitch motion, that
  part does net work. The harness measured longitudinal kinetic energy gains of +19 % to +151 %
  over 0.10–0.30 m plateaus at 3–12 km/h, at every frame rate.
- **Probe frame.** A first support-face probe offset its start along the strut-frame tangent. On a
  pitched body that tangent flips sign near a corner, so the probe missed the plateau and fell
  back to the edge normal. That left 0.3–57 J of residual horizontal work. Probing in the world
  frame fixed it.

## Fix & Guardrail
- The force follows the face that supports the contact. A 0.10 m world-down probe starts 5 cm
  above the contact point and 1 cm further from the wheel centre. It falls back to world up when
  it misses or finds a wall. Code: `WheelContact.probeOrigin` / `supportDirection`, and
  `WheelContactQuery.resolveSupportDirection` in the runtime.
- `StepTraversalTests` (Lune) asserts zero horizontal suspension work and no kinetic energy gain
  on 27 traversals at 20 / 60 / 240 FPS. It also asserts zero drift at rest by an edge. Its
  negative controls require the strut axis to gain energy and the edge normal to push a resting
  car, so a future direction swap fails loudly.
- DriveBench: `ObstacleEdgeRest`, `ObstacleStepCoastLowSpeed`, `ObstacleTallStepCoast`,
  `ObstacleWallCoast` and `FlatCoastControl`.
