# Learning-0006: A Low-Speed Hold Below Clutch Engagement Gives Random Entry Speeds

- **Date:** 2026-12-11
- **Version:** `v0.8.0` -> `v0.8.1`
- **Subsystem:** `apps/demo-place`

## Symptom
Issue #39. The obstacle coasts (`FlatCoastControl`, `ObstacleStepCoastLowSpeed`,
`ObstacleTallStepCoast`, `ObstacleWallCoast`) passed or failed from run to run on the same
runtime. Six full serial runs entered gate G below target every time, by 0.77–0.91 km/h on
average, and four of them missed the ±1 km/h entry limit. The post-entry checks never failed.

## Root Cause
The test driver, not the vehicle:
- A proportional speed hold needs an error to produce any throttle, so it settles under target.
  The 5 m run-up also ended at the throttle cap for 10 km/h.
- Fixing only the steady-state error with a PI hold made the spread worse (4.17–5.82 km/h for
  5 km/h). Its first anti-windup froze the integral whenever the throttle was clamped at 0, so the
  car settled 1.2 km/h above target (7.25 km/h for 6). After that fix, a wide integral band still
  wound up during the approach and produced a slow overshoot cycle.
- Underneath both: below `clutchEngageSpeedMs` (3.0 m/s) a throttle under about 0.05 makes the
  drivetrain surge by about ±0.5 km/h between frames. Any driver that holds a constant low speed
  sits in that regime and releases at a random point of the surge. Zero throttle (the coast) and
  throttle above about 0.07 (steady acceleration) are both smooth.

## Fix & Guardrail
`ObstacleApproach` tracks a speed reference that rises with constant acceleration (0.3 m/s²)
along the lane and reaches the target exactly at the release gate R, so the throttle stays in the
smooth regime until release. The rest position follows from the target. Entry spread dropped to
≤ 0.21 km/h over 27 entries. Every run now reports release and gate speeds, distances, time, step
counts and a `t:v_ref:v:u` trace. An invalid entry or control fails with its own verdict
(`invalid-entry`, `invalid-control`), so it cannot be mistaken for an obstacle speed gain.
Spec: `docs/specs/wheel-contact-edge-force.md` §5.3, "Entry approach".

When a DriveBench maneuver needs a precise low speed, reach it while accelerating; do not hold it.
