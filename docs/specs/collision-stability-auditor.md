# Spec: Hotfix v0.5.1 — Collision Hull, Seat-Entry Stability, Wheel Jitter Fix & PhysicsAuditor

- **Phase / Target Version:** `v0.5.1` -> `v0.5.2` — Stability & Collision Hotfix (between Phase 4 and Phase 5)
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
> Edge contacts and the suspension force direction were later revised in [wheel-contact-edge-force](./wheel-contact-edge-force.md) (v0.8.1).

Resolve three Studio-observed physical bugs — (1) seat-entry impulse/jump, (2) high-frequency visual wheel jitter, and (3) wheel/chassis collision penetration on high drops, curbs, and high-speed impacts — and introduce a 60 Hz automated `PhysicsAuditor` in `DriveBench` plus an optional `F8` 3D `DebugOverlay` so similar regressions are detected automatically.

Included in `v0.5.1`:
- **`CollisionHullBuilder` (`packages/core/src/Server/CollisionHullBuilder.luau`):** Builds a frictionless `#CollisionHull` welded to `DriveSeat` with ground clearance above the lowest wheel bottom, and sets `CanCollide = false` on loose visual `Body`/`Misc` parts.
- **Zero-Impulse Seat Entry (`ChassisInitializer.luau`, `Client/init.luau`, `DriveSession.luau`):** `NoCollisionConstraint` between `#CollisionHull` and occupant character parts, synchronous `DriveSession` attachment when initialized, initial `Spherecast` sync (`SuspensionRuntime.syncInitial`), and `0.25 s` entry rest-damping grace window.
- **Elevated `Spherecast` & Hard Bottom-Out (`Suspension.luau`, `SuspensionRuntime.luau`, `CornerTractionStep.luau`, `DefaultPhysics.luau`):** `CastStartMarginMeters = 0.55`, `bottomedOut` flag with energy-capped stop impulse, uniaxial suspension impulse strictly along chassis `UpVector` (eliminating edge-normal obstacle boost), `MIN_SURFACE_NORMAL_DOT_UP = 0.35` with `surfaceNormalDotUp` scaling, tire contact-normal fallback (`normal:Dot(chassisUp) < 0.80`), and `PreRender` visual travel smoothing.
- **`DebugOverlay` (`packages/core/src/Client/DebugOverlay.luau`):** `F8`-toggled 3D visualization of `#CollisionHull`, corner cast lines, and contact spheres.
- **`PhysicsAuditor` & 6 Stability Scenarios (`apps/demo-place/`):** 60 Hz `Heartbeat` + `PreRender` invariant auditor (`SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`, `ObstacleCoastNoBoost`).

**Out of scope for `v0.5.1`:**
- Multiplayer snapshot networking (`Phase 5`, `v0.6.0`).
- IAS / Audio API / `PluginContext` SDK (`Phase 6`, `v0.7.0`).

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs / API Reference:**
  - `WorldRoot:Spherecast(origin, radius, direction, params)`: returns `nil` if the initial sphere overlaps a collidable part at `origin`. Keeping `origin` inside `#CollisionHull` above the hull bottom guarantees `origin` stays clear of the ground.
  - `NoCollisionConstraint`: disables physical collision resolution between `Part0` and `Part1` without affecting `Raycast` / `Spherecast` or `SeatWeld` attachment.
  - `HandleAdornment` (`BoxHandleAdornment`, `SphereHandleAdornment`, `LineHandleAdornment`) parented to `Workspace.Terrain` with `Adornee = Workspace.Terrain` or part reference for zero-physics debug rendering.
- **Existing Codebase Baseline:**
  - `docs/adr/0002-shapecast-suspension-and-fps-invariance.md`
  - `packages/physics/src/Suspension.luau`, `packages/core/src/Server/ChassisInitializer.luau`, `packages/core/src/Shared/SuspensionRuntime.luau`, `packages/core/src/Client/init.luau`, `packages/core/src/Client/DriveSession.luau`.

## 3. Mathematical Model & Exact Formulas (SI)
### 3.1 `#CollisionHull` Clearance & `Spherecast` Margin
Let `minWheelBottomLocalY` be the lowest wheel bottom Y in `weightBrick` local space (`studs`), and `maxWheelRadiusM` be the largest wheel radius (`m`).
$$\text{clearance}_m = \max(0.18,\; 0.55 \cdot R_{\max})$$
The `#CollisionHull` bottom sits at:
$$y_{\text{hull,bottom}} = y_{\text{wheel,bottom,min}} + \text{studs}(\text{clearance}_m)$$
With `CastStartMarginMeters = 0.55`, the `Spherecast` origin lies $0.55\text{ m}$ above the suspension mount point, well above `y_hull_bottom`, so even at `hitDistanceMeters == 0` (`bottomedOut`), `#CollisionHull` arrests vertical motion before the `Spherecast` origin can enter the floor.

### 3.2 Hard Bottom-Out Energy-Capped Stop & Rest Deadband (`Suspension.luau`)
> The current damping equations (no deadband, bottomed rate floor) are in [wheel-contact-edge-force](./wheel-contact-edge-force.md) §3.1 (since v0.8.1).

- **Compression velocity deadband:** if $|v_c| < 0.015\text{ m/s}$, treat $v_c = 0$ to eliminate solver micro-oscillation at rest.
- **Hard bottom-out:** when grounded and `hitDistanceMeters <= 0.005` (`bottomedOut = true`) with $v_c > 0$:
  $$F_{\text{stop}} = \frac{m_c}{\Delta t}\left(1 - e^{-25 \Delta t}\right) v_c$$
  added to `normalForceN` (strictly energy-capped: $F_{\text{stop}}\Delta t < m_c v_c$).

### 3.3 `PreRender` Visual Wheel Travel Smoothing (`SuspensionRuntime.luau`)
Given interpolated target travel $y_{\text{target}} = \operatorname{clamp}(y_{\text{prev}} + (y_{\text{curr}} - y_{\text{prev}})\alpha,\, 0,\, L_{\text{rest}})$:
- If $|y_{\text{target}} - y_{\text{vis}}| < 0.0005\text{ m}$, snap $y_{\text{vis}} = y_{\text{target}}$.
- Otherwise filter exponentially: $y_{\text{vis}} \leftarrow y_{\text{vis}} + (y_{\text{target}} - y_{\text{vis}})(1 - e^{-35 \Delta t_{\text{render}}})$.

## 4. Expected Behavior & Edge Cases
- **Seat Entry:** Entering `DriveSeat` on flat ground triggers zero collision impulse against `#CollisionHull`, attaches `DriveSession` synchronously if initialized, and keeps drift `< 0.15 m` and peak speed `< 1.5 km/h`.
- **Wheel Jitter:** Visual wheel Y-delta reversals stay `< 2.5 mm` at rest and `< 5.0 mm` at cruise.
- **4 m Drop & High-Speed Wall Impact:** `#CollisionHull` + hard bottom-out prevent ground penetration (`<= 0.12 m`) and wall tunneling (`z >= -141.5 m`).
- **20 cm Bumps / 15° Ramp:** `#CollisionHull` clearance avoids false scraping while guiding wheels cleanly over obstacles.

## 5. Verification Plan
1. **Static & Lune Unit Tests (`.\scripts\check.ps1`):**
   - StyLua, Selene, Umbilical sourcemap, Luau LSP (`standard` + `roblox`), Lune tests (including `bottomedOut` and 4 m drop invariance), and `check-docs-sync.luau` (`<= 300` lines/module).
2. **20-Scenario Studio `DriveBench` + 60 Hz `PhysicsAuditor` (`umbilical test --hidden`):**
   - All 15 existing scenarios plus `SeatEntryStability`, `WheelJitterCheck`, `HighDropNoPenetration`, `HighSpeedWallImpact`, and `ObstacleCurbCheck`.
