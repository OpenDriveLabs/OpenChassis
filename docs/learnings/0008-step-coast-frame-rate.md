# Low-speed step coast loses speed before front-wheel support

- Date: 2026-12-12
- Version: `v0.8.0`, DriveBench branch at `2fc80d5`
- Subsystem: `apps/demo-place`, `packages/core`, `packages/physics`
- Tracking: [#49](https://github.com/OpenDriveLabs/OpenChassis/issues/49) and [PR #48](https://github.com/OpenDriveLabs/OpenChassis/pull/48)

## Measurement

Run `scripts/drivebench.ps1 -Show -Scenarios ObstacleStepCoastMultiFps` with the
same 120, 60 and 20 FPS targets and the same limits as
[the wheel-contact specification, §5.4](../specs/wheel-contact-edge-force.md).
The run uses the Default tune, Fixed Studio physics stepping, and an eight-second coast
after the server sees the gate. The Studio frame cap was temporarily set to 240.

The temporary trace recorded the existing per-step position, velocity and front contact,
plus chassis height, front-left compression and damper force, and the four tire actuators'
combined force along the lane. Samples use the pre-physics pose and the commands computed
from that pose. Trace rows were emitted in small batches after all three measurement
windows. Two initial attempts put the entire trace in the report and hit a Studio log
output limit. Those reports did not contain a usable playtest result.

At each distance, use the first forward crossing on the front-mount datum. Apply the
specification's entry-speed correction at each distance for the diagnostic speed
comparison. Estimate tire impulse by summing commanded longitudinal force times
the recorded simulation interval, with fractional intervals at the crossings.
Compare this with the longitudinal momentum change using the Default tune's nominal
1,440 kg mass. This checks the contribution of the commanded tire force without
isolating the individual terms that generate it.

## Results

| Attempt | 120 target wall mean / median / simulation (Hz) | Outcome | Entry-corrected 20 FPS deficit at 1.5 m / 7 m (km/h) |
|---|---|---|---|
| 3 | 101.9 / 114.4 / 120.0 | Unsupported reference; diagnostic only | 0.158 / 1.736 |
| 4 | 112.7 / 120.0 / 120.0 | All rates measured in band; reference passed; 60 and 20 FPS comparison `behaviour` | 0.159 / 1.650 |
| 5 | 98.4 / 104.9 / 120.0 | Unsupported reference; diagnostic only | 0.188 / 1.835 |
| 6 | 103.6 / 114.5 / 120.0 | Unsupported reference; diagnostic only | 0.156 / 1.277 |

The deficit was already visible at 1.5 m, with flat chassis height and before any front
obstacle-support bracket (earliest endpoint across the traces: 1.626 m). In attempt 4 the
client entry speeds at the mount datum were 5.999, 6.018 and 6.036 km/h at 120, 60 and
20 FPS. At 20 FPS the deficit was 0.24 km/h at 2 m, 0.77 at 5.25 m, 1.10 at 5.5 m and
1.65 at 7 m. The jump from 5.25 to 5.5 m spans the front support loss and drop. In that
attempt the 20 FPS run also failed its own drive-impulse check (1.17 N·m·s versus the
existing 1 N·m·s limit). PR #48's earlier qualified run reproduced the exit-speed
discrepancy with zero positive drive impulse at all rates.

| Attempt 4, gate to 7 m | 120 FPS | 60 FPS | 20 FPS |
|---|---:|---:|---:|
| Estimated commanded tire impulse (N·s) | −563 | −764 | −1,219 |
| Longitudinal momentum change at nominal mass (N·s) | −568 | −768 | −1,224 |

Longitudinal suspension work was zero in all four traces. In attempt 4 the sampled
front-left load peak at 20 FPS was 6,014 N versus 5,448 N at 120 FPS, at about 1.80
and 1.79 m. At those peaks the 20 FPS corner was about 11 mm more compressed,
and its damper force was −986 N versus −1,233 N. These are measurements at each
trace's peak, not the same state evaluated with two timesteps.

## Isolated tire replay

In Lune, step `PacejkaTire.solveCorner` with the Default tire tune, dry Concrete and
the Sport compound. Use a fixed 6 km/h contact speed, 3,530 N normal load, 360 kg
corner mass, a 0.32 m radius, zero drive, zero lateral speed and zero camber.
Start the wheel at rolling speed, feed back `wheelOmegaNextRadSec` each step and
average force over seconds 3–5. The controls below each change one input or tune
setting in the replay only.

| Replay | Mean longitudinal force at 120 Hz (N) | 60 Hz (N) | 20 Hz (N) |
|---|---:|---:|---:|
| Default, zero brake torque | −17.0 | −32.2 | −49.7 |
| Default, constant 10 N·m brake torque | −41.0 | −47.6 | −55.3 |
| Zero brake torque, rolling resistance disabled | −3.0 | −1.9 | −0.5 |
| Zero brake torque, wheel angular velocity held at rolling speed | −55.6 | −55.6 | −55.6 |
| Zero brake torque, low-speed blend inactive at 6 km/h | −4.1 | −5.0 | −35.8 |
| Zero brake torque, wheel spin damping disabled | −13.9 | −30.3 | −49.2 |

The rate-dependent drag reproduces at a fixed load without the step or engine
braking. Removing rolling resistance reverses and strongly reduces the small
remaining difference. Holding wheel angular velocity at rolling speed eliminates
the difference to the displayed precision. The simplified replay isolates a
mechanism that can explain the measured tire-impulse trend. It does not reproduce
the vehicle's load, pitch and wheel-state trajectories on the obstacle.

## Code path and next test

[`DriveSession`](../../packages/core/src/Client/DriveSession.luau) invokes suspension and
traction once per client `PreSimulation` and passes a clamped frame interval.
[`SuspensionRuntime`](../../packages/core/src/Shared/SuspensionRuntime.luau) queries the
mounts and writes the support forces. [`CornerTractionStep`](../../packages/core/src/Client/CornerTractionStep.luau)
uses the resulting normal load and support weight and writes the tire forces.
Roblox's [RunService reference](https://create.roblox.com/docs/reference/engine/classes/RunService#PreSimulation)
and [timestep guide](https://create.roblox.com/docs/physics/adaptive-timestepping) distinguish
the callback cadence from the physics solver's worldsteps.

[`PacejkaTire`](../../packages/physics/src/PacejkaTire.luau) adds rolling resistance
to the longitudinal chassis force, then uses that combined force in the
`-fx * radius` wheel torque. A negative rolling force can therefore accelerate
the simulated wheel and the resulting positive slip can offset rolling drag.
Both the slip-transfer cap and the angular update depend on the timestep.
Zero throttle can also produce engine braking in
[`Powertrain`](../../packages/physics/src/Powertrain.luau), which
[`CornerTractionStep`](../../packages/core/src/Client/CornerTractionStep.luau)
passes to the tire solver. A physics specification can evaluate separating the
rolling-resistance and slip-reaction torque paths and define their energy effects.
Validate any proposal first in the fixed-load replay, then in matched-entry flat
coasts and the existing obstacle check with its current limits. Record brake torque,
wheel angular velocity, slip and tire force if a vehicle-level discrepancy remains.
