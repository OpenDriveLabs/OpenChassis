# Learning-0001: Shapecast Origin Penetration, Server-Client Handover Impulse & High-Frequency Audit Gaps

- **Date:** 2026-12-08
- **Phase / Version:** `v0.5.1`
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
4. **Test blindness:** `TelemetryRecorder` sampled only at 20 Hz and measured only net displacement/peak speed, ignoring frame-to-frame wheel jitter, wheel-bottom ground penetration, and un-reset seat entry.

## Fix & Guardrail
- Added frictionless `#CollisionHull` (`CollisionHullBuilder.luau`) with `CanCollide = false` on loose visual `Body`/`Misc` parts, elevated `CastStartMarginMeters = 0.55`, and added an energy-capped hard bottom-out impulse + `0.015 m/s` damper deadband in `Suspension.luau`.
- Added `NoCollisionConstraint` between `#CollisionHull` and occupant character parts, synchronous `DriveSession` attachment, `SuspensionRuntime.syncInitial`, `0.25 s` entry rest grace damping, and `PreRender` visual travel smoothing (`updateVisualWheels`).
- Built `PhysicsAuditor.luau` (60 Hz `Heartbeat` invariant monitor) and 5 permanent `DriveBench` scenarios (`SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`) plus `F8` 3D `DebugOverlay.luau`.
