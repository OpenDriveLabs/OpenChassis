# Spec: Wheel Contact Classification & Strut-Axis Suspension Force on Obstacle Edges

- **Target Version:** `v0.8.1` (fix, issue #29)
- **Status:** Draft
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Fix the two mechanisms behind the rejected v0.8.1 release candidate, where the demo car lost grip
over obstacles and surged forward at low speed or over larger obstacles:

1. **Edge-normal force (spurious push).** `SuspensionRuntime.step` applies the suspension force
   along the `Spherecast` hit normal whenever its **world** `Y >= 0.85`
   (`packages/core/src/Shared/SuspensionRuntime.luau:152`). On a step edge the sphere touches the
   corner, so the normal points from the corner to the wheel centre. With `r = 0.34 m` and the
   centre `0.16 m` past either edge of a `0.20 m` step,
   $n_y = \sqrt{r^2 - 0.16^2}/r = 0.882$ and $|n_{long}| = 0.16/r = 0.470$. About 3.8 kN acts
   rearward at the leading edge and forward at the trailing edge, with no drive torque.
2. **Silent initial overlap (false support loss).** `WorldRoot:Spherecast` does not report parts
   the sphere already intersects at its origin. `castWheel`
   (`SuspensionRuntime.luau:23-39`) then falls back to one centre ray. If that ray misses, the
   corner is treated as airborne without checking what is under the wheel or flagging the overlap.
   It then gets zero load, and `CornerTractionStep` / `PacejkaTire` give it no grip.

Deliverables:
- A pure `packages/physics/src/WheelContact.luau` (support weight, ray-profile distance, travel
  envelope classification) and a core `packages/core/src/Shared/WheelContactQuery.luau` that runs
  the Roblox queries. `SuspensionRuntime` (285 lines) delegates to it and stays <= 300 lines.
- The suspension force is applied along the chassis strut axis (`weightBrick.CFrame.UpVector`),
  never along the hit normal or world `+Y`.
- Explicit contact states (`Airborne`, `Supported`, `Blocked`) and an `overlapAtOrigin` flag per
  corner, exposed to diagnostics.
- A per-channel work ledger (suspension, tire, aero, propulsion torque, collision residual) for
  DriveBench diagnosis.
- Deterministic regressions (Lune + DriveBench) for both mechanisms, plus new permanent DriveBench
  scenarios in the default run.

**Out of scope:** tire enveloping / effective-road-plane models (longitudinal obstacle resistance
from the tire); a wheel collision body; changes to spring, damper, bump-stop or tire formulas;
multiplayer snapshot format.

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs / API Reference** (read in `Roblox/creator-docs`, `content/en-us/reference/engine/`):
  - `WorldRoot:Spherecast(position: Vector3, radius: number, direction: Vector3, params: RaycastParams): RaycastResult?`:
    "this method does not detect BaseParts that **initially** intersect the shape". `Distance` is
    how far the shape travelled to the hit and `Position` is the intersection point. Maximum
    radius is 256 studs and maximum distance 1024 studs. It returns `nil` if nothing eligible is
    hit. <https://create.roblox.com/docs/reference/engine/classes/WorldRoot#Spherecast>
  - Engine team, *Introducing Shapecasts* (2023-05-05): "shapecasts do not return hits with parts
    that they already collide with", and "shapecasts do not use a margin yet". A part that is
    infinitesimally close does not register.
    <https://devforum.roblox.com/t/introducing-shapecasts/2320655/1>
  - `RaycastParams.Margin` (now documented, default `0`): expands the cast shape uniformly; for
    `Spherecast` radius and margin are the same thing. Not used here, because it does not change
    the initial-overlap rule. <https://create.roblox.com/docs/reference/engine/datatypes/RaycastParams>
  - `WorldRoot:Raycast(origin, direction, params): RaycastResult?`: direction magnitude is the
    tested length (max 15,000 studs). The docs do not say what happens when the origin is inside a
    part, so this spec does not rely on it (see §3.2).
  - `WorldRoot:GetPartBoundsInRadius(position, radius, overlapParams): {BasePart}`: tests
    **bounding boxes** (conservative for non-block shapes). `GetPartsInPart` is the exact,
    costlier alternative. <https://create.roblox.com/docs/reference/engine/classes/WorldRoot#GetPartBoundsInRadius>
  - `RaycastResult.Normal`: "the normal vector of the intersected face". For a sphere touching an
    edge, it is the edge-to-centre direction measured by the issue probe.
  - `VectorForce`: with `RelativeTo = World` the force is in world coordinates. With
    `ApplyAtCenterOfMass = false` it is applied at `Attachment0`, so an off-COM force also applies
    torque. <https://create.roblox.com/docs/reference/engine/classes/VectorForce>
- **Mechanics:**
  - Work–energy theorem $W_{net} = K_B - K_A$ (OpenStax *University Physics Vol. 1*, §7.3)
    and instantaneous power $P = \vec F \cdot \vec v$ (§7.4).
    <https://openstax.org/books/university-physics-volume-1/pages/7-3-work-energy-theorem>,
    <https://openstax.org/books/university-physics-volume-1/pages/7-4-power>
  - Circle geometry: a circle of radius $r$ whose centre is at horizontal offset $x$ from a point
    touches that point when the centre is $\sqrt{r^2 - x^2}$ above it.
- **Prior art (not adopted):** Bullet `btRaycastVehicle.cpp` applies the suspension force along
  the contact normal, scaled by $-1/(\hat n \cdot \hat d_{wheel})$ and clipped when that dot is
  $\ge -0.1$ (`m_clippedInvContactDotSuspension`).
  <https://github.com/bulletphysics/bullet3/blob/master/src/BulletDynamics/Vehicle/btRaycastVehicle.cpp>
  That rule gives exactly the horizontal edge reaction this issue removes, so it is rejected
  (§3.3).
- **Existing OpenChassis code and docs inspected:**
  - `packages/core/src/Shared/SuspensionRuntime.luau:19-39` (`castWheel`, `MIN_GROUND_DOT_UP = 0.25`),
    `:118-135` (input from hit), `:150-159` (force direction gate `contactNormal.Y >= 0.85`),
    `:204-253` (visual wheels reuse `castWheel`).
  - `packages/physics/src/Suspension.luau:49` (`MIN_SURFACE_NORMAL_DOT_UP = 0.25`), `:116-133`
    (ground guard), `:163-169` (`normalScale = surfaceNormalDotUp` multiplies the load).
  - `packages/core/src/Shared/SuspensionCornerInit.luau:93-98` (`VectorForce`, `RelativeTo = World`),
    `:145-149` (`RaycastParams`: exclude car, `RespectCanCollide = true`).
  - `packages/core/src/Client/CornerTractionStep.luau:109-125` (tire load
    `max(normalForceN, 0.35·springForceN)`, tire frame falls back to `chassisUp` when
    `contactNormal·chassisUp < 0.80`).
  - `packages/core/src/Shared/Tunes/DefaultPhysics.luau:25-38` (`RestLength 0.42 m`,
    `CastStartMarginMeters 0.55`).
  - `apps/demo-place/src/server/DriveStabilityManeuvers.luau:206-288` (`ObstacleCurbCheck`,
    `ObstacleCoastNoBoost`), `TestTrackBuilder.luau:129-156` (bump field: 0.05 / 0.10 / 0.20 m,
    0.6 m long), `PhysicsAuditor.luau`.
  - `packages/physics/tests/PropertyVehicle.luau`, `PropertyEnergy.luau` (pure 4-corner vehicle
    and mechanical-energy tabulation).
  - ADR-0002, `docs/specs/shapecast-suspension.md`, `docs/specs/collision-stability-auditor.md`,
    `docs/learnings/0001-shapecast-collision-and-handover.md`, `CHANGELOG.md` 0.5.3.

### 2.1 Reconciliation of existing docs with the code
| Document | States | Code today | This spec |
|---|---|---|---|
| `shapecast-suspension.md` §3.3 | impulse along $\hat n$ via `ApplyImpulseAtPosition` | `VectorForce` since 0.5.3 | strut axis $\hat u$, `VectorForce` |
| `collision-stability-auditor.md` §1 | force strictly along chassis `UpVector`, `MIN_SURFACE_NORMAL_DOT_UP = 0.35` | hit normal if world `Y >= 0.85`, threshold `0.25` | strut axis $\hat u$; thresholds `0.25` / `0.50` (§3.2) |
| Learning-0001 root cause 4 | edge boost fixed by up-axis force | regressed by the 0.5.3 `VectorForce` migration | restored, with regression tests |
| ADR-0002 Decision 1 | `ApplyImpulseAtPosition` | `VectorForce` | ADR-0002 gets an amendment note (§5.4) |

The `Spherecast` "returns `nil` if the sphere already intersects geometry" note in both specs
matches the official docs. Neither spec defines what happens next. §3.2 defines it.

## 3. Mathematical Model & Exact Formulas (SI)
Axes: forward `-Z` (`LookVector` $\hat f$), right `+X`, up `+Y` (`UpVector` $\hat u$), all from
`weightBrick.CFrame`. Lengths in metres. Studs are converted only through `Units` at the Roblox
boundary.

Per corner: wheel radius $r$, rest length $L$ (`restLengthMeters`), cast margin $m$
(`CastStartMarginMeters`), mount $\mathbf p_m$, origin $\mathbf o = \mathbf p_m + \hat u\, m$.
Constants (in `WheelContact`):

| Name | Value | Meaning |
|---|---|---|
| `C_MIN` | `0.25` | $\hat n\cdot\hat u$ below this is never support (wall / grazing contact) |
| `C_FULL` | `0.50` | $\hat n\cdot\hat u$ at or above this gives full support |
| `OVER_TRAVEL_M` ($\delta$) | `0.15` | largest accepted travel above the mount; same as the visual clamp at `SuspensionRuntime.luau:224` |
| `PROFILE_OFFSET` ($k$) | `0.7` | longitudinal ray offsets $x_i \in \{-k r, 0, +k r\}$ |

### 3.1 Candidate distance and travel
A candidate is a wheel-centre sweep distance $d$ (from $\mathbf o$ along $-\hat u$) with a
surface normal $\hat n$:
- **Sphere candidate:** $d = $ `Spherecast.Distance`, $\hat n = $ `Normal`.
- **Ray-profile candidate:** a ray from $\mathbf o + \hat f x_i$ along $-\hat u$, with length
  $m + L + \sqrt{r^2 - x_i^2}$, that hits at distance $d_i$ gives the circle-equivalent centre
  distance
  $$d = d_i - \sqrt{r^2 - x_i^2}$$
  so the wheel circle touches the hit point (circle geometry, §2).

Travel (`hitDistanceMeters`) is $h = d - m$. Compression is unchanged:
$x = \operatorname{clamp}(L - h, 0, L)$.

### 3.2 Classification (`WheelContact.classify`, pure)
Let $c = \hat n \cdot \hat u$ (non-finite $\Rightarrow$ `Airborne`).
1. No candidate, or $h > L$ $\Rightarrow$ **Airborne**: no load.
2. $c < C_{MIN}$, or $h < -\delta$ $\Rightarrow$ **Blocked**: the surface is a wall, or lies above
   the wheel's reachable envelope. No load. Chassis collision (`#CollisionHull`) handles it.
3. Otherwise **Supported**, with support weight
   $$w(c) = \operatorname{clamp}\left(\frac{c - C_{MIN}}{C_{FULL} - C_{MIN}},\, 0,\, 1\right)$$
   $w$ is a continuity guard, not a physical law. Without it, load would jump between full and
   zero when an edge contact crosses $C_{MIN}$. For an edge contact at horizontal offset $s$,
   $c = \sqrt{r^2 - s^2}/r$, so $w = 1$ for $s \le 0.866\,r$ ($0.294$ m for $r = 0.34$).

**Query order (`WheelContactQuery.query`, per corner per fixed step):**
1. Run `Spherecast(o, r, -û·(m+L))`. If it returns a candidate classified **Supported** with
   $w = 1$, use it. This is the hot path, and its cost is the same as today.
2. Otherwise compute `overlapAtOrigin`: `GetPartBoundsInRadius(o, r, overlapParams)`, with the
   same filter as the `RaycastParams`, returns at least one part. This is only diagnostic and
   ray-guard input. Bounding boxes can over-report, never under-report.
3. Cast the 3 profile rays. Drop a ray whose origin lies inside the oriented box of any part from
   step 2. The test uses `part.CFrame:PointToObjectSpace` against `Size/2` for `Block` parts and
   always drops for other shapes, which is conservative. This keeps a ray started inside a solid
   from passing through it and reporting the floor below as support.
4. Of all **Supported** candidates (sphere and remaining rays), take the smallest $d$, which is
   the first contact of the wheel profile. If none exists, report **Blocked** if any candidate
   was Blocked, else **Airborne**.

`syncInitial`, `step` and `updateVisualWheels` all use this query, so visual travel matches the
physics.

### 3.3 Force (`SuspensionRuntime.step`)
The spring, bump-stop and damper scalar $F_s$ and the compression velocity
$v_c = -\mathbf v(\mathbf p_m)\cdot\hat u$ stay as in `shapecast-suspension.md` §3.2 and
`collision-stability-auditor.md` §3.2. In `Suspension.solveCornerInto`, the multiplier
`normalScale = surfaceNormalDotUp` is replaced by $w$:
$$F_z = \min\!\big(\max(0, F_{spring} + F_{bump} + F_{damper})\cdot w,\; F_{max}\big)$$
$\Rightarrow$ `normalForceN`. After ARB transfer, the world force on `susForce` is
$$\mathbf F_{sus} = \hat u \, F_z \cdot \text{FORCE\_N\_TO\_ROBLOX}$$

Consequence: with a level chassis, $\mathbf F_{sus}\cdot\hat f = 0$ exactly at both edges. The
issue's 3.8 kN longitudinal component becomes 0. On a slope the chassis is tilted, so
$\hat u \approx \hat n_{slope}$ and uphill/downhill behaviour still comes from gravity and the
tire (Ramp15/Ramp30 unchanged).

Accepted trade-off: wheels give no horizontal obstacle resistance; that is the enveloping model,
out of scope. Tall obstacles are stopped by `#CollisionHull` (`Blocked` corners carry no load).
The tire keeps its own frame rule (`CornerTractionStep:123`) and gets load $F_z$.

### 3.4 Work ledger (diagnosis, `packages/core/src/Client/ContactWorkLedger.luau`)
Each fixed step $\Delta t$, accumulate with $P = \mathbf F\cdot\mathbf v$ at each force's
application point:
- $W_{sus} = \sum \Delta t\,\sum_{corners} \mathbf F_{sus}\cdot\mathbf v(\mathbf p_{att})$, plus
  its longitudinal part $W_{sus,long}$ (force and velocity projected on the horizontal travel
  direction).
- $W_{tire}$ (tire `VectorForce`) and $W_{aero}$, computed the same way.
- $\int \max(0, T_{drive})\,dt$ over the driven corners (propulsion actually applied).
- Mechanical energy $E = \tfrac12 M |\mathbf v_{com}|^2 + M g\, y_{com}$ from `AssemblyMass`
  (kg via `Units`), `AssemblyLinearVelocity` and `AssemblyCenterOfMass`.
- Collision residual $W_{coll} = \Delta E - (W_{sus} + W_{tire} + W_{aero})$. By the work–energy
  theorem, this includes hull/obstacle contact and the error of sampling continuous forces at the
  fixed step.

The ledger is exposed through the DriveBench bridge with per-corner contact-state counts keyed by
the hit `Instance.Name`. Disabled outside DriveBench, it costs nothing.

## 4. Expected Behavior & Edge Cases
- **0 km/h / rest on an edge:** a car parked with its front wheel centres 0.16 m past the trailing
  edge of a 0.20 m plateau gets no longitudinal suspension force. It stays put, held by
  `stepParkedDamping` / tire rest damping like on flat ground. Baseline: creeps forward.
- **Leading edge / climb:** the corner is Supported on the edge with $w = 1$ for $s \le 0.866r$.
  Load rises continuously as the edge enters the profile, and there is no Airborne gap between the
  sphere and ray candidates.
- **Initial overlap:** never silently Airborne. `overlapAtOrigin = true` is reported, and support
  comes from the ray profile when it exists within reach. Issue fixture: 1.18 m block, origin
  1.37 m above the floor, 0.16 m beyond the face. The floor is out of reach, because the deepest
  profile contact is $m + L + r = 1.31$ m below $\mathbf o$, against 1.37 m. The expected result
  is therefore **Airborne + overlap**, with zero load, which is correct. The block top is above
  the envelope, so it is never support.
- **Walls / steep faces:** grazing contacts ($c < 0.25$) and surfaces more than 0.15 m above the
  mount are Blocked, never drivable.
- **Genuinely airborne** (drop, jump): no candidate within $m + L$ $\Rightarrow$ Airborne, zero
  load. `SuspensionDrop` and `HighDropNoPenetration` are unchanged.
- **Slopes:** Ramp15 / Ramp30 give $c \approx 1$, so $w = 1$, and the force is along the tilted
  $\hat u$. `SuspensionSlope` must not change beyond noise.
- **Multi-FPS (20 / 60 / 240):** classification and $w$ depend only on geometry at the fixed step.
  The damper energy cap is unchanged. Contact transitions add no $\Delta t$ term.
- **Invalid config:** $r \le 0$ falls back to the existing radius default
  (`SuspensionCornerInit:169`). $L \le 0$ is handled by the existing ground guard. NaN normals or
  distances give Airborne, never NaN force.
- **Performance:** the hot path is still one `Spherecast` per corner. The fallback (1 overlap
  query + 3 rays) runs only on misses. `ProfilerSanity` budgets are unchanged.

## 5. Verification Plan
Every new regression first runs on the baseline (`main` at `0c28fe7`). The PR reports the
before/after values. Expected baseline failures are marked *(baseline: fail)*.

### 5.1 Lune (`.\scripts\check.ps1`)
- `WheelContactTests.luau`: $w(0.25) = 0$, $w(0.5) = w(1) = 1$, monotonic. Profile distance
  equals $d_i - \sqrt{r^2 - x_i^2}$. Classification boundaries: $h = L + 10^{-6}$ is Airborne,
  $h = -0.149$ is Supported, $h = -0.151$ is Blocked, $c = 0.249$ is Blocked. NaN input is
  Airborne.
- `solveCornerInto` with $c = 0.47$ and $w = 1$ gives the full static load. The old rule gave
  $0.47\times$.
- Property test `StepTraversalEnergy` (extends `PropertyVehicle` with a per-corner ground height
  from the analytic circle-vs-step profile): coasting with no drive torque at 3 / 6 / 12 km/h over
  0.10 / 0.20 / 0.30 m plateaus at 20 / 60 / 240 FPS. Horizontal KE never exceeds entry by more
  than 0.1 %. Mechanical + spring energy does not increase over the traversal (tolerance 0.5 % of
  entry). Per-corner load has no Airborne gap while the profile is within reach.

### 5.2 DriveBench probes (static, deterministic)
`ContactEdgeProbe`: a one-corner `SuspensionState` on an anchored probe part, built through
`SuspensionCornerInit`. It calls `SuspensionRuntime.step` once per pose, like the issue probe.
- **A, edges:** 0.20 m step, centre ±0.16 m outside each edge. $|\mathbf F\cdot\hat f| \le
  0.01\,|\mathbf F|$ and $\mathbf F\cdot\hat u > 0$ *(baseline: fail, ≈0.47)*.
- **B, overlap, out of reach:** the issue's 1.18 m fixture gives `overlapAtOrigin`, Airborne and
  $F = 0$. It is never Supported on the block.
- **B′, overlap, in reach:** the same block with the origin 1.20 m above the floor gives
  Supported on the floor, through the ray profile, and $F > 0$.
- **C, wall:** a vertical face grazing the sphere, with no floor in reach, gives Blocked and
  $F = 0$.
- **D, transitions:** sweep the centre from −0.50 to +0.50 m in 0.01 m steps around each edge of
  the 0.20 m step. No longitudinal force anywhere. While the profile is in reach the corner is
  Supported. Between adjacent samples, $|\Delta F_z| \le 0.15\,m_c g$ outside the bump-stop zone.

### 5.3 DriveBench maneuvers (new, added to `scripts/drivebench.ps1` defaults and `MANEUVER_RUNNERS`)
New `ObstacleLane` in `TestTrackBuilder`: separate lanes holding a 0.20 m × 3.0 m plateau, a
0.30 m × 3.0 m plateau and a 1.18 m wall, with a flat control lane of equal length. Approach
uses a closed-loop throttle to the target speed. The throttle is released 3.0 m before the first
edge, and entry speed is measured at the front-axle edge crossing (must be within ±1 km/h).
`ObstacleEdgeRest` and `ContactEdgeProbe` need no approach. Every coast window asserts
$\int \max(0,T_{drive})\,dt \le 1$ N·m·s. If the powertrain creeps at zero throttle, the
scenario selects neutral and documents it.

| Scenario | Setup | Pass |
|---|---|---|
| `FlatCoastControl` | flat lane, 6 km/h and 10 km/h, coast 8 m | reference exit speed $v_{ctl}(x)$ |
| `ObstacleStepCoastLowSpeed` | 0.20 m plateau, 6 km/h | interaction: ≥ 1 front and ≥ 1 rear corner Supported on the plateau ≥ 0.1 s; $v_{exit} \le v_{ctl} + 0.5$ km/h at matched distance; peak horizontal speed ≤ entry + 0.5 km/h; $W_{sus,long} \le 50$ J *(baseline: fail)* |
| `ObstacleTallStepCoast` | 0.30 m plateau, 10 km/h | the same, or a stop against the plateau with Blocked contacts; no corner Airborne while the profile is in reach |
| `ObstacleWallCoast` | 1.18 m wall, 5 km/h | 0 Supported steps on the wall; height gain ≤ 0.10 m; stops (< 0.5 km/h) without tunnelling; speed never > entry + 0.3 km/h; $W_{sus,long} \le 50$ J |
| `ObstacleEdgeRest` | front wheel centres 0.16 m past the 0.20 m trailing edge, zero input, 3 s | drift ≤ 0.05 m, peak speed ≤ 0.5 km/h *(baseline: fail expected)* |

All five also keep the auditor invariants (no NaN, `maxGroundPenetrationM <= 0.18`,
`maxVerticalVelMs <= 4.5`, `minUpY > 0.90`). Each result string prints entry/exit speed,
$W_{sus}$, $W_{sus,long}$, $W_{tire}$, $W_{coll}$, drive-torque integral and contact-state counts,
so that suspension, tire, propulsion and collision effects stay separate.

**Must stay green, thresholds unchanged:** `SuspensionBumps`, `SuspensionSlope`,
`SuspensionDrop`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`,
`ObstacleCoastNoBoost`, `WheelJitterCheck`, `RestStability`, `ProfilerSanity`, and the rest of the
default suite.

### 5.4 Docs updated by the implementation PR
- This spec: set `Status: Verified`.
- `shapecast-suspension.md` §3.3 and `collision-stability-auditor.md` §1: point to this spec for
  force direction and thresholds.
- Learning-0001: note the 0.5.3 regression of root cause 4 and the overlap gap.
- ADR-0002: add an amendment note covering `VectorForce` actuators since 0.5.3, force along the
  strut axis, and explicit contact classes. There is no new ADR: this restores ADR-0002's model
  and does not replace it.
- Report the full `.\scripts\check.ps1` and `.\scripts\drivebench.ps1` results in the PR.
