# Learning-0001: Shapecast Origin Penetration, Server-Client Handover Impulse & High-Frequency Audit Gaps

- **Date:** 2026-12-08
- **Phase / Version:** `v0.5.1` -> `v0.5.2`
- **Subsystem:** `packages/physics` | `packages/core` | `apps/demo-place`

## Symptom
Manual Studio playtesting revealed three defects missed by the 20 Hz endpoint `DriveBench` metrics:
1. Sitting in `DriveSeat` triggered an uncommanded jump/lunge on entry.
2. Wheels exhibited visible high-frequency vertical jitter (`PreRender` vs fixed-step beat).
3. High drops (`4 m`), curbs, and high-speed impacts caused wheels to lose ground collision or the chassis to clip through geometry.

## Root Cause
1. **Handover & character collision:** `Server/init.luau` stopped applying suspension as soon as `Occupant ~= nil`, while `Client/init.luau` deferred `DriveSession.create()` via `task.spawn`, leaving 1–3 physics frames with zero suspension; simultaneously, the seated character collided with vehicle parts before becoming `Massless`, and `DriveSession` initialized `prevTravelMeters` to static sag instead of actual `Spherecast` contact.
2. **Wheel visual beat:** `FixedTimestep` runs `0` or `2` substeps on render frames where `dtSim` varies slightly around `1/60`, and `SuspensionRuntime` applied raw un-filtered travel to `Motor6D.C0` without a velocity deadband at rest.
3. **Origin penetration & missing chassis hull:** `CastStartMarginMeters` was `0.25 m` and `Body`/`#Weight` had `CanCollide = false` with no dedicated `#CollisionHull`; when an impact compressed past `restLengthMeters`, the `Spherecast` origin entered the ground collider (Roblox `Spherecast` returns `nil` when starting inside a part), disabling wheel support completely.
4. **Obstacle edge-normal catapult (`v0.5.2`):** Applying suspension impulses along `corner.contactNormal` and measuring `compressionVelocityMs` along `-pointVelMs:Dot(normal)` caused `Spherecast` hits against the front/rear corners of bumps and curbs to inject phantom horizontal forward thrust ("boost").
5. **Test blindness:** `TelemetryRecorder` sampled only at 20 Hz and measured only net displacement/peak speed, ignoring frame-to-frame wheel jitter, wheel-bottom ground penetration, un-reset seat entry, and energy gain while coasting over obstacles.

## Fix & Guardrail
- Added frictionless `#CollisionHull` (`CollisionHullBuilder.luau`) with `CanCollide = false` on loose visual `Body`/`Misc` parts, elevated `CastStartMarginMeters = 0.55`, and added an energy-capped hard bottom-out impulse + `0.015 m/s` damper deadband + `MIN_SURFACE_NORMAL_DOT_UP = 0.35` in `Suspension.luau`.
- Applied suspension impulses strictly along chassis `UpVector` at `mountWorld`, measured `compressionVelocityMs` along `up`, and fell back to `chassisUp` in `CornerTractionStep.luau` when `contactNormal:Dot(chassisUp) < 0.80`.
- Added `NoCollisionConstraint` between `#CollisionHull` and occupant character parts, synchronous `DriveSession` attachment, `SuspensionRuntime.syncInitial`, `0.25 s` entry rest grace damping, and `BindToRenderStep(Character)` visual travel smoothing + `Spherecast` render ground clamp.
- **Regression note (`v0.8.1`):** `v0.5.3` brought root cause 4 back by applying the force along
  the hit normal whenever its world `Y >= 0.85`. The strut-axis fix above also pumped energy
  through pitch. Both are replaced by the support-face direction, see
  [Learning-0004](./0004-suspension-force-direction-on-edges.md).
- Built `PhysicsAuditor.luau` (60 Hz `Heartbeat` + client `BindToRenderStep(Last)` invariant monitor) and 6 permanent `DriveBench` scenarios (`SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`, `ObstacleCoastNoBoost`) plus `F8` 3D `DebugOverlay.luau`.
