# Fixed-rate vehicle simulator

- **Target** Test suite for #53
- **Status** Verified with the expected failures listed below
- **Owner** OpenDriveLabs

## 1. Goal and scope

Run an AWD Default car in Lune with one controller update per
1/20, 1/60, 1/120 or 1/240 s. Use integer frame counts, as the virtual driver
in `packages/core/src/Client/DriveSession.luau:146–181` passes the clamped frame
time directly. A common 60 Hz accumulator would hide controller rate errors.
Only the fixture integrates a body. No production model or API changes.

## 2. Sources and fixture

- Use `packages/physics/tests/PropertyGen.luau:34–62` to load the shipped
  `Shared/Tunes/DefaultPhysics.luau` and `Default.luau:20–26,69–73,172–192,225,242–275`
  with stubs for enums and type imports. Read mass (1440 kg), front fraction (0.44),
  gravity (35 studs/s² via `Units`), CG offset (0.12 studs above wheel centres),
  AWD, automatic and enabled assists. See `Server/ChassisInitializer.luau:66–84`.
- Use the 2.7 m wheelbase, 0.34 m radius and 1.6 m track of
  `packages/physics/tests/PropertyVehicle.luau:12,107–125` and dry Concrete
  from `TireRateTests.luau`. The tune omits these dimensions. The live rig reads
  wheel size and positions (`Server/WheelRigBuilder.luau:111`,
  `Client/DriveStateInit.luau:47–59`).
  The fixture approximates the rig and its inertia. Axes are +X right, +Y up, −Z forward.
- [Baraff, Rigid Body Simulation I, §§2.3–2.11](https://www.cs.cmu.edu/~baraff/sigcourse/notesd1.pdf)
  gives point velocity, rotation, momentum and inertia (eqs. 2–31 to 2–34).
  Use the velocity-first step in `StepTraversal.run`.

## 3. Model and order (SI)

1. Extend the axle point masses to four corners in the horizontal CG plane.
   With front fraction f and wheelbase b, front/rear distances are b(1−f), bf.
   Each principal inertia is Σ mᵢ times squared perpendicular distance to its axis.
   Point velocity is v + ω × r. Start at calibrated sag, mount height above wheel
   centre = rest − sag (`Shared/SuspensionCornerInit.luau:142–188`).
2. Intersect the strut with a plane of unit normal n at travel
   (mount·n − radius)/(up·n), or reuse the longitudinal `StepGeometry.luau`
   sweep and ray from `StepTraversal.query` for the full-width step. Its supporting
   faces are horizontal. Use `WheelContact`, `ContactSolve`, `Suspension` with
   −v_mount·up, dynamic camber then donor-limited anti-roll transfer
   (`Shared/SuspensionRuntime.luau:26–51,94–168`).
3. Mirror `Client/VehicleDriveController.luau:87–231` and `CornerTractionStep.luau:62–207`
   in tests because the glue accesses engine objects. Run Steering, Assists on
   previous slips, Powertrain and drag at CG, then SurfaceMap and PacejkaTire
   (including TireContact). Split axle torque equally, recover ABS scale with
   1−exp(−10 dt), project steered forward onto the support plane, right = forward × n.
   Pass −g times each tangent's Y component to the tire predictor.
4. Sum gravity, drag, support at mounts and tires at wheel centres once per frame.
   Follow [wheel contact §3.5, Runtime cadence](./wheel-contact-edge-force.md)
   and `apps/demo-place/default.project.json:30` (Fixed). Hold world forces and
   their frame-start torques for N = max(1, round(240 dt)) worldsteps of h = dt/N.
   Only the rigid body advances at 240 Hz (12, 4, 2 or 1 steps per frame).
   Each step updates v += h ΣF/m, L += h Σ(r × F), x += h v, ω = R I⁻¹ Rᵀ L.
   Advance basis vectors by h (ω × axis) and re-orthonormalize.
   Reject non-finite state. The fixed fixture has no external configuration.

## 4. Edge cases and rate bounds

Compare max minus min across all four rates, alongside absolute checks below.
Allow 3 km/h peak and brake-entry speed spread (about two 20 Hz frames at
8 m/s² for discrete pedal and shift timing), and 1.5 m launch or braking
distance spread (one 20 Hz frame at 30 m/s). Allow 10° per steering leg
for turn-in and reversal timing and 0.2 g
peak lateral spread at a common 20 Hz sample cadence. A 1 s flat rest must
agree within 0.01 m. On a 15° grade hold the service brake for 3 s with
≤0.05 m drift and ≤0.02 m spread, retaining the edge-rest drift budget.
Check final speed <0.05 m/s as in `TirePowertrainTests.luau:183–195`.
Select manual during braking and hold to avoid automatic reverse below
1.2 m/s (`PowertrainShift.luau`). Stop within 2.5 s to ≤0.5 km/h.
Use the single-tire 0.1 km/h spread budget for final stop and grade speeds.
Allow 0.1 km/h spread in final coast speed and excess over flat coast
(one fifth of the boost limit).

## 5. Verification

`scripts/check.ps1` runs `packages/physics/tests/run.luau`. Inputs and thresholds
follow `apps/demo-place/src/server/{DriveManeuvers,TelemetryRecorder,ObstacleEdgeManeuvers,ObstacleTrackBuilder}.luau`.
Keep all DriveBench runs for engine integration, including casts, constraints,
replication and plugins.

| DriveBench maneuver | Lune coverage or Studio-only |
| --- | --- |
| RestStability | 1 s, distance <0.5 m, up Y >0.98 |
| StraightAcceleration | 3 s full throttle, >40 km/h, >15 m, up Y >0.95 |
| BrakeAndReverse | 2 s launch >25 km/h then brake to stop, up Y >0.95. Repeat from a rolling 50 km/h to isolate braking. Reverse stays in Studio |
| StepSteerLeftRight | 35% throttle, 1.5 s each, yaw <−10° then >10°, lateral >0.15 g, up Y >0.95 |
| SuspensionSlope | 15° hold, up Y >0.85. Powered climb stays in Studio |
| FlatCoastControl, ObstacleStepCoastLowSpeed | Start rolling at 6 km/h with fronts 2 m before a 0.20 × 3 m step. Compare 5 s signed speeds at matched distance (linear interpolation, identical entries). Flat end ≤6.3 km/h, ≥3 loaded obstacle frames, peak and excess ≤entry +0.5 and ≤0.5 km/h respectively, positive drive impulse ≤1 N·m·s, rise ≤0.85 m, up Y >0.90. Approach stays in Studio |
| BrakeAndSteer, SurfaceGripComparison | Studio-only combined input and material strips |
| SuspensionDrop, SuspensionBumps, HighDropNoPenetration | Studio-only drop and bump tracks |
| SeatEntryStability, WheelJitterCheck, HighSpeedWallImpact | Studio-only occupancy, visual joints and hull collisions |
| ObstacleCurbCheck, ObstacleCoastNoBoost, ObstacleEdgeRest, ObstacleTallStepCoast, ObstacleWallCoast | Studio-only rig and obstacle variants |
| Static checks including ContactEdgeProbe, ProfilerSanity | Studio-only scene, casts and budgets |

### Expected failures

The held-force regression compares a 50 ms interval at every controller rate
against twelve individual 240 Hz steps. The seven driving tests always run and
print all rates. `sim/VehicleTests.luau` allows only these named failures.

| Issue | Scenarios | Failing checks |
| --- | --- | --- |
| [#66](https://github.com/OpenDriveLabs/OpenChassis/issues/66) | StraightAcceleration, BrakeToStop | Peak speed and distance spreads, plus brake-entry speed spread |
| [#65](https://github.com/OpenDriveLabs/OpenChassis/issues/65) | SlopeHold | Absolute drift on the 15° grade |

If a listed check fails, the scenario logs `[XFAIL]` and its issue number.
An unexpected pass of the scenario fails CI with `[XPASS]`. Remove the
expectation in the fix PR and keep the bounds. Other failures, exceptions
and non-finite values still fail CI. See the [diagnostic controls](../learnings/0009-vehicle-sim-cadence.md).

## Known gaps

The fixture duplicates the engine-facing initialization, contact query, anti-roll
transfer, steering and assist inputs, torque allocation and force projection in
`SuspensionCornerInit`, `WheelContactQuery`, `SuspensionRuntime`, `DriveStateInit`,
`VehicleDriveController`, `CornerTractionStep` and `DriveSession`. Keep the source
ranges in the test functions in sync. The straight, symmetric step uses the known
upward face normal. Only Studio checks the support probe, collision hull, assembly
inertia, constraint solver, replication and plugin hooks.
