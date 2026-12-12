# Spec: Wheel Contact Classification & Support-Face Suspension Force on Obstacle Edges

- **Target Version:** `v0.8.1` (fix, issue #29)
- **Status:** Implemented in PR #30. Rev. 3 is under independent review there; it becomes
  Verified when that review approves it and the full DriveBench run passes.
- **Owner:** OpenDriveLabs

## 0. Revision 3 (implementation findings)
Rev. 2 was reviewed and approved. While implementing it, the `StepTraversal` harness (§5.1) showed
that its force direction fails its own assertion (a). Rev. 3 records that and the other changes.
Rev. 3 changes the model (force direction, classification cosine), so it needs its own independent
review under AGENTS.md. That review runs on PR #30, and the PR is not merged before it approves.

**Force direction: support face, not strut axis.** §3.3 is replaced as follows.
- The force acts along the normal of the face that supports the first contact. A short probe
  finds it: a `Raycast` along world −Y, `PROBE_LENGTH_M` = 0.10 m long. It starts
  `PROBE_RISE_M` = 0.05 m above the contact point and `PROBE_INSET_M` = 0.01 m further from the
  wheel centre, measured horizontally. A contact under the centre (< 1 mm) is probed in place.
- If the probe misses, or the face has $n_y \le$ `C_MIN`, the direction is world up.
- The edge-to-centre vector never enters the force. On level ground and plateau tops the force
  is vertical, so fixture A's $|\mathbf F\cdot\hat f| = 0$ still holds. On a ramp it follows the
  ramp normal.
- Helpers: `WheelContact.probeOrigin`, `WheelContact.supportDirection` and
  `WheelContact.forceVector`. The runtime uses them in
  `WheelContactQuery.resolveSupportDirection`, and Lune uses the same helpers.
- Why the strut axis failed: the chassis pitches as an axle climbs. The strut force
  $F_z\hat u$ then has a horizontal part $F_z\sin\theta$. That part is correlated with the
  pitch motion, so it pumps longitudinal energy.
- Lune evidence. Same body, free-rolling tires, no drive, 0.10 / 0.20 / 0.30 m plateaus,
  3 / 6 / 12 km/h, fixed steps of 1/20, 1/60 and 1/240 s:

| Direction | Max $K_{long}$ gain over entry | Rest 0.16 m before a 0.20 m face, 3 s |
|---|---|---|
| strut axis (rev. 2) | +19 % … +151 % | drifts 0.86 m |
| edge normal (baseline) | 0 % (only loses energy) | drifts 2.5 m |
| support face (rev. 3) | 0 %, $W_{sus,long} \le 0$ in all 27 runs | 0.000 m |

**Classification cosine (rev. 3, review of PR #30).** Rev. 2 classified a candidate with
$c = \hat n\cdot\hat u$, the strut axis. With the chassis tilted 30° toward a vertical wall, a
face hit inside the travel then has $c = \sin 30° = 0.5$ and gets full weight, so the wall would
carry the suspension and give grip.
- Rev. 3 uses $c = \min(\hat n\cdot\hat u,\ n_y)$ (`WheelContact.supportCosine`), where $n_y$ is
  the world-up component.
- A world-vertical face ($n_y = 0$) is therefore Blocked before any load is computed.
- An edge with a reachable top keeps $n_y > 0$, so it stays Supported. Its centre ray also finds
  the top face.
- Lune covers both cases with a 30° tilt in `WheelContactTests`, and so does `ContactEdgeProbe`
  fixture T.

**ARB order (rev. 3, review of PR #30).** §3.3 is now implemented as written: the raw ARB force is
clamped to ± the donor load first, then multiplied by $\min(W_L, W_R)$
(`WheelContact.arbTransferN`). Example: raw 1000 N, donor 100 N and $W = 0.2$ transfer 20 N,
not 100 N.

**Combination module.** The candidate combination (§3.3) is
`ContactSolve.solveCandidatesInto` in `packages/physics/src/ContactSolve.luau`. It is not
`WheelContact.combine`: `WheelContact` cannot require `Suspension` without a cycle, and
`Suspension.luau` would pass 300 lines.

**`ContactEdgeProbe` (§5.2), as implemented.** It is a DriveBench static check and uses the real
`WheelContactQuery` + `ContactSolve` on anchored fixtures. Each fixture is reported next to the
baseline query and force rule.

| Fixture | This PR | Baseline |
|---|---|---|
| Flat | Supported, 3517 N | 3517 N |
| A, lead / trail edge | Supported, 2151 N, horizontal fraction 0.000 | 1898 N, horizontal fraction 0.470 |
| B, 1.18 m block, no support in reach | Airborne, 0 N | 0 N |
| E, overlapped block beside a reachable floor | Supported, 3517 N (= flat) | 3517 N |
| T, 30° tilted chassis against a wall | Blocked, 0 N | 4608 N |

B and E are the initial-overlap cases of issue #29. The sphere skips the overlapped part. B then
has zero load, and E keeps the floor support.

**DriveBench evidence (§5.3), as implemented.**
- Interaction is proven in each run:
  - (i) a corner Supported or Blocked on the named obstacle for ≥ 3 frames, read on the client by
    `ContactAudit`; or
  - (ii) the `#CollisionHull` within 0.05 m of the face.
- Each run also reports the signed lane speed, the corner states and the peak load on the
  obstacle, and the positive drive-torque impulse (≤ 1 N·m·s).
- Coasts are compared with `FlatCoastControl`, entered with the same proportional speed hold.
  Entry speeds still differ by a few tenths of a km/h, and at matched distance that gap grows as
  the car slows. The comparison therefore shifts the control's kinetic-energy loss to the run's
  entry speed: $v_{pred}(d)^2 = v_G^2 + v_{ctl}(d)^2 - v_{ctl,G}^2$, with
  $v(d) \le v_{pred}(d) + 0.5$ km/h (0.3 for the wall).

**Not in this PR (follow-up).** These are diagnosis and measurement tools:
- the overlap flag and the `GetPartBoundsInRadius` query (§3.4 step 2), with the runtime keeping
  the baseline sphere-plus-ray overlap behaviour that `ContactEdgeProbe` B/E pins down;
- `ContactWorkLedger` (§3.6);
- `ObstacleStepCoastMultiFps` (§5.4), where Lune `StepTraversal` covers 20 / 60 / 240 FPS with
  fixed steps.

## 1. Goal & Scope
This spec fixes the mechanisms behind the rejected v0.8.1 release candidate. In that candidate the
demo car lost grip over obstacles and surged forward at low speed or over larger obstacles.

1. **Edge-normal force (spurious push).** `SuspensionRuntime.step` applies the suspension force
   along the `Spherecast` hit normal whenever its **world** `Y >= 0.85`
   (`packages/core/src/Shared/SuspensionRuntime.luau:152`). On a step edge, the sphere touches
   the corner, so the normal points from the corner to the wheel centre. Take `r = 0.34 m` and a
   wheel centre `0.16 m` past either edge of a `0.20 m` step. Then
   $n_y = \sqrt{r^2 - 0.16^2}/r = 0.882$ and $|n_{long}| = 0.16/r = 0.470$, so about 3.8 kN acts
   rearward at the leading edge and forward at the trailing edge, with no drive torque.
2. **Edge load loss.** `Suspension.solveCornerInto` multiplies the load by
   $c = \hat n\cdot\hat u$ (`Suspension.luau:163-167`). An edge contact therefore carries only
   $c\times$ its spring load: 0.882× at 0.16 m and 0.47× at 0.30 m. This is a false loss of
   usable support, and the tire grip drops with it.
3. **Silent initial overlap.** `WorldRoot:Spherecast` ignores parts that the sphere already
   intersects. `castWheel` (`SuspensionRuntime.luau:23-39`) then falls back to a single centre
   ray, and nothing records that the overlap happened.

Deliverables:
- `packages/physics/src/WheelContact.luau`, pure. It holds the weights, candidate combination,
  load and force-vector helpers, and both the runtime and Lune use it.
- `packages/core/src/Shared/WheelContactQuery.luau`, which runs the Roblox queries.
  `SuspensionRuntime` (285 lines) delegates to it and stays at or under 300 lines.
- The suspension force is applied along the supporting face normal (rev. 3, §0; rev. 2 said the
  chassis strut axis), never along the edge-to-centre hit normal.
- Explicit contact states (`Airborne`, `Supported`, `Blocked`) and an overlap flag with defined
  certainty.
- A load that is continuous across competing surfaces and across classification boundaries.
- An SI work ledger for DriveBench diagnosis.
- Deterministic Lune and DriveBench regressions, including the same traversal at measured
  20 / 60 / 240 FPS.

**Out of scope:**
- Tire enveloping / effective-road-plane models (longitudinal obstacle resistance from the tire).
- A wheel collision body.
- Changes to the spring, damper, bump-stop, tire or powertrain formulas.
- Multiplayer snapshot format.
- Non-convex support parts (unions, meshes) beyond the conservative rules in §3.4.

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs / API Reference.** Each entry was read in `Roblox/creator-docs`,
  `content/en-us/reference/engine/`.
  - `WorldRoot:Spherecast(position: Vector3, radius: number, direction: Vector3, params: RaycastParams): RaycastResult?`:
    "this method does not detect BaseParts that **initially** intersect the shape". `Distance` is
    the travel to the hit, and `Position` is the intersection point. The method hits a `BasePart`
    or a `Terrain` cell. Maximum radius is 256 studs and maximum distance is 1024 studs.
    <https://create.roblox.com/docs/reference/engine/classes/WorldRoot#Spherecast>
  - Engine team, *Introducing Shapecasts* (2023-05-05): "shapecasts do not return hits with parts
    that they already collide with". Only the initially intersecting part is skipped, so other
    parts can still be hit. The post also says "shapecasts do not use a margin yet".
    <https://devforum.roblox.com/t/introducing-shapecasts/2320655/1>
  - `RaycastParams.Margin` (default `0`): for `Spherecast`, radius and margin are the same thing.
    It is not used here, because it does not change the initial-overlap rule.
    <https://create.roblox.com/docs/reference/engine/datatypes/RaycastParams>
  - `WorldRoot:Raycast(origin, direction, params): RaycastResult?`: the direction magnitude is the
    tested length. The docs do not say what happens to an origin that is inside a part, so this
    spec never casts from such an origin (§3.4).
  - `WorldRoot:GetPartBoundsInRadius(position, radius, overlapParams): {BasePart}`: tests
    **bounding boxes**, so it can over-report. `WorldRoot:GetPartsInPart(part, overlapParams)`
    performs an exact geometric check.
    <https://create.roblox.com/docs/reference/engine/classes/WorldRoot#GetPartBoundsInRadius>
  - `OverlapParams`: `ExcludeInstances`, `CollisionGroup`, `RespectCanCollide` (use `CanCollide`
    instead of `CanQuery`), `MaxParts` ("zero represents no limit") and `Tolerance` (0 to 0.05
    studs). <https://create.roblox.com/docs/reference/engine/datatypes/OverlapParams>
  - `RaycastResult.Normal`: "the normal vector of the intersected face".
  - `VectorForce`: with `RelativeTo = World` the force is in world coordinates. With
    `ApplyAtCenterOfMass = false` it acts at `Attachment0`.
    <https://create.roblox.com/docs/reference/engine/classes/VectorForce>
  - `RunService.PreSimulation(deltaTimeSim)`: fires every frame before physics. After it, "the
    simulation then runs, potentially multiple times". `deltaTimeSim` is the time this frame
    steps physics, not accounting for throttling.
    <https://create.roblox.com/docs/reference/engine/classes/RunService#PreSimulation>
  - *Adaptive timestepping* guide: physics runs at 240 Hz by default, about 4 worldsteps per
    60 FPS frame, and `Fixed` mode is 240 Hz. The demo place sets
    `PhysicsSteppingMethod = "Fixed"` (`apps/demo-place/default.project.json:30`).
    <https://create.roblox.com/docs/physics/adaptive-timestepping>
- **Mechanics** (OpenStax *University Physics Vol. 1*):
  - Work–energy theorem, $W_{net} = K_B - K_A$ (§7.3).
  - Power, $P = \vec F\cdot\vec v$ (§7.4).
  - Rotational work and power, $P = \tau\omega$ (§10.8).
  - <https://openstax.org/books/university-physics-volume-1/pages/7-3-work-energy-theorem>,
    <https://openstax.org/books/university-physics-volume-1/pages/7-4-power>,
    <https://openstax.org/books/university-physics-volume-1/pages/10-8-work-and-power-for-rotational-motion>
  - For one rigid body, Newton's second law at the centre of mass gives
    $M\,\dot{\vec v}_{com} = \sum \vec F$. The translational energy therefore changes by
    $\sum \vec F\cdot\vec v_{com}$, whatever the application points.
- **Geometry:**
  - A circle of radius $r$ whose centre is at horizontal offset $s$ from a point touches that
    point when the centre is $\sqrt{r^2-s^2}$ above it.
  - A convex body lies entirely on the inner side of each of its face planes. The proof in §3.4
    uses this.
- **Prior art (not adopted):** Bullet `btRaycastVehicle.cpp` applies the suspension force along
  the contact normal, scaled by $-1/(\hat n\cdot\hat d_{wheel})$ and clipped at $-0.1$
  (`m_clippedInvContactDotSuspension`). That is exactly the horizontal edge reaction this issue
  removes.
  <https://github.com/bulletphysics/bullet3/blob/master/src/BulletDynamics/Vehicle/btRaycastVehicle.cpp>
- **Existing OpenChassis code and docs inspected:**
  - `packages/physics/src/Suspension.luau:49,108-181`: the baseline solver, restated in §3.1.
  - `packages/core/src/Shared/SuspensionRuntime.luau:19-39,105-162,204-253` and
    `SuspensionCornerInit.luau:93-98,145-149`: `VectorForce` uses `RelativeTo = World`, and
    `RaycastParams` excludes the car model, uses `RespectCanCollide = true` and
    `IgnoreWater = true`.
  - `packages/core/src/Client/DriveSession.luau:143-186` and `packages/core/src/Server/init.luau:52-60`:
    `SuspensionRuntime.step` runs once per `PreSimulation`, with
    `dt = clamp(dtSim, 1/240, 1/20)`.
  - `packages/core/src/Client/CornerTractionStep.luau:109-125`: tire load
    $\max(F_z, 0.35\,F_{spring})$, and a tire frame that falls back to the chassis up axis when
    $\hat n\cdot\hat u_{chassis} < 0.80$.
  - `packages/core/src/Shared/Tunes/DefaultPhysics.luau:25-38`: $f_n$ 1.55 / 1.65 Hz,
    $\zeta$ 0.52 / 0.80, $L = 0.42$ m, $m = 0.55$ m.
  - `apps/demo-place/src/server/DriveStabilityManeuvers.luau:206-288`, `TestTrackBuilder.luau:129-156`
    and `PhysicsAuditor.luau`.
  - `packages/physics/tests/PropertyVehicle.luau` and `PropertyEnergy.luau`.
  - ADR-0002, `shapecast-suspension.md`, `collision-stability-auditor.md`, Learning-0001,
    `CHANGELOG.md` 0.5.3.

### 2.1 Reconciliation of existing docs with the code
| Document | States | Code today | This spec |
|---|---|---|---|
| `shapecast-suspension.md` §3.2–3.3 | contact-normal velocity, raw-$\Delta t$ damper, impulse along $\hat n$ | mount velocity along $\hat u$, $\max(\Delta t, 1/60)$ horizon, `VectorForce` | restates the code as the baseline (§3.1); force along $\hat u$ |
| `collision-stability-auditor.md` §1, §3.2 | force along chassis `UpVector`; `MIN_SURFACE_NORMAL_DOT_UP = 0.35`; 25 s⁻¹ stop term; 0.015 m/s deadband | hit normal if world `Y >= 0.85`; `0.25`; rate floor 15 s⁻¹; no deadband | force along $\hat u$; boundary `0.25` (§3.3); keeps the code's 15 s⁻¹ and no deadband |
| Learning-0001, root cause 4 | edge boost fixed by up-axis force | regressed by the 0.5.3 `VectorForce` migration | restored, with regressions |
| ADR-0002, Decision 1 | `ApplyImpulseAtPosition` | `VectorForce` | amendment note (§5.5) |

## 3. Mathematical Model & Exact Formulas (SI)
Axes come from `weightBrick.CFrame`: forward `-Z` (`LookVector`, $\hat f$), right `+X`, and up
`+Y` (`UpVector`, $\hat u$). Lengths are in metres. Studs are converted only through `Units`.

The per-corner quantities are:
- $r$: wheel radius.
- $L$: `restLengthMeters`.
- $m$: `CastStartMarginMeters`.
- $m_c$: corner mass.
- $\mathbf p_m$: the mount.
- $\mathbf o = \mathbf p_m + \hat u\,m$: the cast origin.

### 3.1 Baseline solver: unchanged, restated from `Suspension.luau:108-181`
Inputs are the travel $h$ (`hitDistanceMeters`), the compression velocity
$v_c = -\mathbf v(\mathbf p_m)\cdot\hat u$ (mount point velocity, `SuspensionRuntime.luau:120,125`)
and the step $\Delta t$.
- $x = \operatorname{clamp}(L - h, 0, L)$, $k_{eff} = \min(k, m_c/\Delta t^2)$ (raw $\Delta t$),
  and $F_{spring} = k_{eff}\,x$.
- $F_{bump} = k_{eff}\,s_b\,\max(0, x - L r_b)^2 / \max(L(1-r_b), 0.01)$, with
  $r_b = \operatorname{clamp}(\text{ratio}, 0.1, 0.99)$ and $s_b = \max(\text{stiffRatio}, 0)$.
- Damper:
  - Horizon $\Delta t_c = \max(\Delta t, 1/60)$.
  - Rate $\lambda = c/m_c$, with $c = c_{bump}$ if $v_c \ge 0$ and $c_{rebound}$ otherwise.
  - If $h \le 0.005$ (bottomed out) and $v_c > 0$, then $\lambda \leftarrow \max(\lambda, 15\ \text{s}^{-1})$.
  - $F_{damper} = \dfrac{m_c}{\Delta t_c}\left(1 - e^{-\operatorname{clamp}(\lambda\Delta t_c, 0, 50)}\right) v_c$.
  - No deadband is applied.
- Cap: $F_{max} = \max(8\,m_c g,\ 1.15\,F_{spring})$.
- Old load: $F_z = \min(\max(0, F_{spring}+F_{bump}+F_{damper})\cdot c,\ F_{max})$. This spec
  replaces only the factor $c$ (§3.3).

### 3.2 Candidates
A candidate $j$ is a wheel-centre sweep distance $d_j$ from $\mathbf o$ along $-\hat u$, with a
normal $\hat n_j$, a hit `Instance` and travel $h_j = d_j - m$. There are at most two candidates:
- **Sphere**: `Spherecast(o, r, -û·(m+L))`, with $d = $ `Distance`.
- **Centre ray**: `Raycast(o, -û·(m+L+r))`. A hit at $d_{ray}$ gives $d = d_{ray} - r$.

The longitudinal ray profile from rev. 1 is removed. Rays at $\pm 0.7r$ are contained in the
sphere, so they never find support that the sphere misses, except through overlap. §3.4 shows
that overlap cannot hide reachable support within the stated bounds.

### 3.3 Weights, states and continuous load (`WheelContact`, pure)
Constants: $C_{MIN} = 0.25$, $C_{FULL} = 0.50$, $\delta = 0.15$ m and $\delta_f = 0.05$ m.

$$w_c(c) = \operatorname{clamp}\!\left(\frac{c - C_{MIN}}{C_{FULL}-C_{MIN}}, 0, 1\right), \qquad
w_e(h) = \operatorname{clamp}\!\left(\frac{h + \delta}{\delta_f}, 0, 1\right), \qquad
w_j = w_c(c_j)\,w_e(h_j)$$

- **Supported** iff $w_j > 0$ and $h_j \le L$. One boundary is shared with the solver guard:
  at $c = 0.25$, $w = 0$, so the candidate is not Supported, which matches the existing
  `<= MIN_SURFACE_NORMAL_DOT_UP` test.
- **Blocked** iff $h_j \le L$ and $w_j = 0$: a wall, a grazing contact, or a surface 0.15 m or
  more above the mount.
- The corner state is Supported if any candidate is Supported, else Blocked if any is Blocked,
  else Airborne.
- `w_e` replaces rev. 1's hard 0.15 m cut. Load fades to zero over 0.10–0.15 m of over-travel
  instead of jumping off at full bump.

**Load.** $F(h)$ is the baseline solver output of §3.1 at travel $h$, with the same $v_c$ and
$\Delta t$ for every candidate:
$$F_z = \max_{j\ \in\ \text{Supported}} \min\big(w_j\,F(h_j),\ F_{max}\big), \qquad W = w_{j^*}\ \text{for the maximising } j^*$$

**Continuity, at zero relative velocity.** Each term is continuous in pose:
- $w_j \to 0$ at $C_{MIN}$ and at $h = -\delta$.
- $F(h) \to 0$ as $h \to L$.

A max of continuous terms is continuous. So the load is continuous when a candidate appears or
disappears, and when two surfaces compete. Worked case: an $r = 0.34$ wheel on the floor beside
a 0.20 m step.
- Both surfaces have equal $d$ at horizontal offset $s^* = \sqrt{0.34^2 - 0.14^2} = 0.310$ m.
  There, $c_{edge} = 0.14/0.34 = 0.412$ and $w_{edge} = 0.647$.
- With the old "first supported hit" rule, the load fell from $F$ to $0.647F$ at $s^*$.
- Now $F_z = \max(1\cdot F, 0.647F) = F$ at $s^*$. On the edge side,
  $F_z = \max(0.647\,F(h_{edge}), F(h_{floor}))$. Both terms are continuous and equal at $s^*$.

The step onset of $F_{damper}$ when contact begins with a closing velocity is unchanged
baseline behaviour (energy-capped, §3.1).

**Derived outputs:**
- `compressionMeters` / `wheelTravelMeters` come from the first contact: the minimum $h$ among
  Supported candidates. Visuals and camber already smooth these values.
- Tire load: $F_{tire} = \max(F_z,\ 0.35\,W\,F_{spring}(h_{j^*}))$. This replaces the
  unweighted `0.35·springForceN` floor, so tire load reaches 0 together with $W$.
  `CornerTractionStep` treats the corner as grounded iff the state is Supported and
  $F_{tire} > 0$.
- ARB: the baseline force is clamped to $\pm$ the donor load as today, then multiplied by
  $\min(W_L, W_R)$. A corner with $W = 0$ therefore neither gives nor receives ARB load.

**Force vector (rev. 2, superseded by §0: the direction is the support face, not $\hat u$).**
`WheelContact.forceVector(ux, uy, uz, Fz)` returns $\hat u\,F_z$ in N. The
runtime converts it once, `susForce.Force = forceVector(...) * Units.FORCE_N_TO_ROBLOX`, and the
Lune harness uses the same function. The hit normal never enters the force. With a level
chassis, $\mathbf F_{sus}\cdot\hat f = 0$ exactly at both edges, where the issue measured
≈ 0.47·|F|. On a slope the chassis tilts, so $\hat u \approx \hat n_{slope}$, and uphill and
downhill motion still come from gravity plus the tire. The accepted trade-off is no horizontal
obstacle resistance from the wheels (enveloping is out of scope). The chassis collision hull
stops tall obstacles.

### 3.4 Query order, overlap flag and supported geometry (`WheelContactQuery`)
Per corner, each time the runtime steps (§3.5):
1. Run the sphere. If it is Supported with $w = 1$, use it, set `overlap = Unchecked`, and stop.
   This early exit is exact. Without overlap, the sphere is the first contact of the whole
   profile, so a centre-ray hit has $h_{ray} \ge h_{sphere}$, and $F$ is monotone in $h$ for
   equal $v_c$. With overlap, the skipped part cannot hold reachable support (proof below).
2. Otherwise, `GetPartBoundsInRadius(o, r, overlapParams)` sets `overlap = None` (empty) or
   `Possible` (non-empty; bounding boxes can over-report). The exact `Observed` value exists only
   in DriveBench probes, which call `GetPartsInPart` with an anchored, non-colliding `Ball` probe
   part of diameter $2r$ at $\mathbf o$, excluded from its own filter.
3. Cast the centre ray unless its origin $\mathbf o$ lies inside a returned part. The inside test
   depends on the part:
   - `Block` parts: test the oriented box (`CFrame:PointToObjectSpace` against `Size/2`).
   - Any other shape, `Terrain` or an unknown class: treat as inside, which is conservative and
     skips the ray.
4. Combine the candidates as in §3.3.

**OverlapParams** (built once per vehicle, mirroring the corner `RaycastParams`):
- `ExcludeInstances = {vehicle model}`.
- `CollisionGroup` equal to the raycast's group (`Default` today).
- `RespectCanCollide = true`.
- `MaxParts = 0` (no limit).
- `Tolerance = 0`.

**Supported geometry:**
- Convex `BasePart`s are fully covered.
- `Terrain`, unions and meshes are covered by Spherecast hits only. Their overlap can only be
  `Possible`, and the centre ray is skipped (conservative: possible false Airborne, never false
  support).

**Proof: overlap never hides reachable support on the overlapped convex part.**
- Suppose part $A$ intersects the origin sphere at a point $P$, so
  $(\mathbf P-\mathbf o)\cdot\hat u \ge -r$.
- Reachable support on $A$ means a hit point $Q$ on a face of $A$ with normal $\hat n$ and
  $h > -\delta$. Seen from the centre, $Q$ lies at least $m - \delta + r$ below $\mathbf o$, and
  its lateral offset from $P$ is at most $r$.
- Write $\mathbf P - \mathbf Q = a\hat u + b\hat t$, with $a \ge m - \delta = 0.40$ m and
  $|b| \le r$.
- Let $\alpha = \angle(\hat n, \hat u)$. Convexity requires
  $(\mathbf P - \mathbf Q)\cdot\hat n \le 0$, but
  $(\mathbf P - \mathbf Q)\cdot\hat n \ge a\cos\alpha - |b|\sin\alpha > 0$ whenever
  $\tan\alpha < a/|b|$, that is, $\alpha < \arctan(0.40/0.34) = 49.6°$.
- So for $c = \cos\alpha > 0.648$, overlap with a convex part excludes reachable support on that
  part. Support on other parts is still found, because Spherecast skips only the overlapping
  part.
- Faces with $0.25 < c \le 0.648$ (steeper than 49.6°) are a documented limitation. Those
  corners report `Possible` overlap and stay Airborne, as in the baseline.

The `syncInitial`, `step` and `updateVisualWheels` paths all use this query.

### 3.5 Runtime cadence (unchanged, now specified)
- `SuspensionRuntime.step` runs once per `RunService.PreSimulation`. On the client it runs for the
  driven car (`DriveSession`); on the server it runs for unoccupied cars (`Server/init`).
- It uses $\Delta t = \operatorname{clamp}(dtSim, 1/240, 1/20)$.
- It reads the pre-frame pose and velocity, and writes every `VectorForce`. Roblox then runs
  `deltaTimeSim · 240` Fixed-mode worldsteps (about 1, 4 or 12 at 240, 60 or 20 FPS) with those
  forces held.
- Frames with $dtSim > 1/20$ simulate longer than $\Delta t$ (physics throttling aside).

This spec does not change the cadence. Frame-rate independence of the new behaviour is therefore
not claimed from geometry. It must be measured (§5.4).

### 3.6 Work ledger (diagnosis, `packages/core/src/Client/ContactWorkLedger.luau`)
All forces are SI (N) **before** conversion to Roblox units. Velocities are in m/s and heights in
m. Each runtime step $\Delta t$ uses the frame-start COM velocity $\mathbf v_{com}$
(`AssemblyLinearVelocity` at `AssemblyCenterOfMass`) and $\hat\ell$, the horizontal lane
direction.
- $W_{ch} \mathrel{+}= \Delta t\,\sum \mathbf F_{ch}\cdot\mathbf v_{com}$ and
  $W_{ch,long} \mathrel{+}= \Delta t\,(\sum\mathbf F_{ch}\cdot\hat\ell)(\mathbf v_{com}\cdot\hat\ell)$,
  for each channel $ch \in \{sus, tire, aero\}$. This is a translational balance, because
  rotational work is excluded by construction (§2, Newton at the COM).
- $K_{long} = \tfrac12 M(\mathbf v_{com}\cdot\hat\ell)^2$, and
  $E_{trans} = \tfrac12 M|\mathbf v_{com}|^2 + M g\,y_{com}$, where $M$ is `AssemblyMass`
  converted through `Units` to kg.
- Collision and integration residuals:
  - $W_{coll,long} = \Delta K_{long} - \sum_{ch} W_{ch,long}$. Gravity has no horizontal part on
    a level lane.
  - $W_{coll} = \Delta E_{trans} - \sum_{ch} W_{ch}$. This also absorbs the error of holding
    forces over a frame.
- Propulsion: the torque impulse $\int\max(0, T_{drive})\,dt$ in N·m·s (diagnostic), and the
  drive energy $\int T_{drive}\,\omega_{wheel}\,dt$ in J (§10.8), summed over the driven corners.
- The ledger is exposed through the DriveBench bridge together with per-corner state counts keyed
  by the hit `Instance.Name`. It is off outside DriveBench.

## 4. Expected Behavior & Edge Cases
- **Rest on an edge (0 km/h):** a car with its front wheel centres 0.16 m past the trailing edge
  of a 0.20 m plateau gets no longitudinal suspension force and stays put, like on flat ground.
  The baseline creeps.
- **Leading or trailing edge:** the load is continuous through every handoff (floor → edge →
  plateau top). With $c \ge 0.50$ the corner gets full load; with $c = 0.47$ it gets 0.88× (the
  old rule gave 0.47×).
- **Initial overlap:**
  - In the issue's 1.18 m fixture (§5.2 B), the result is Airborne with zero load: the floor is
    beyond the $m + L + r = 1.31$ m reach, and the block top is above the envelope.
  - When an overlapping obstacle sits beside a reachable floor (§5.2 E), the floor is still found.
- **Walls / steep faces:** grazing contacts and surfaces above the envelope are Blocked and carry
  no load.
- **Genuinely airborne:** no candidate within reach gives zero load. `SuspensionDrop` and
  `HighDropNoPenetration` are unchanged.
- **Slopes:** Ramp15 and Ramp30 give $c \approx 1$, so the corner is fully supported along the
  tilted $\hat u$.
- **Multi-FPS:** the cadence follows §3.5, and invariance is measured (§5.4).
- **Invalid config:** if $r \le 0$, the existing radius default applies (`SuspensionCornerInit:169`).
  $L \le 0$ is caught by the existing guard. A NaN distance or normal makes that candidate absent.
- **Performance:** the hot path is still one `Spherecast` per corner. The fallback (one bounds
  query and one ray) runs only when the hot path does not resolve. `ProfilerSanity` budgets are
  unchanged.

## 5. Verification Plan
Every regression runs first on the baseline (`main` at `0c28fe7`), and the PR reports before and
after values. *(baseline: fail)* marks the expected failures. Fixtures without that mark are
guards.

### 5.1 Lune (`.\scripts\check.ps1`)
- **`WheelContactTests`:**
  - $w_c$ at $c$ = 0.249 / 0.250 / 0.251 / 0.47 / 0.50 / 1 gives 0 / 0 / 0.004 / 0.88 / 1 / 1. The
    state is Blocked at 0.249 and 0.250, and Supported at 0.251.
  - $w_e$ at $h$ = −0.151 / −0.150 / −0.125 / −0.100 gives 0 / 0 / 0.5 / 1.
  - Load at $c = 0.47$ equals 0.88× the static load; at $c \ge 0.50$ it equals 1×.
  - Tire load and ARB transfer at $W$ = 0 / 0.004 / 1 come out as 0, small and baseline.
- **`WheelContactContinuity`:**
  - Drive the actual `WheelContact.combine` with analytic candidates (sphere first contact plus
    centre ray) for an $r = 0.34$ wheel crossing a 0.20 m step.
  - Sweep $s \in [0.25, 0.37]$ in 0.001 m steps on both sides of $s^* = 0.310$.
  - Between adjacent samples, $|\Delta F_z| \le 0.02\,m_c g$, and at $s^*$ the load equals the
    floor load.
- **`StepTraversal` (pitch-plane harness):**
  - The harness is a 2-axle rigid body with longitudinal, heave and pitch DOF and free-rolling
    tires with zero drive.
  - Candidates come from analytic circle-vs-step geometry, are combined by `WheelContact.combine`,
    and are applied as the vector from `WheelContact.forceVector`, so both the selection and the
    force direction are exercised.
  - Runs cover 3 / 6 / 12 km/h over 0.10 / 0.20 / 0.30 m plateaus, at fixed steps of 1/20, 1/60
    and 1/240 s.
  - Asserts:
    - (a) $K_{long}$ never exceeds entry by more than 0.1 %, and $W_{sus,long} = 0$ (≤ 10⁻⁶ J).
    - (b) The energy balance includes the profile work. The moving contact does work
      $W_{prof} = \sum_j\int F_{z,j}\,\dot y_{g,j}\,dt$, where $\dot y_{g,j}$ is the rate of
      change of contact height under corner $j$. The assertion is
      $\Delta(E_{mech} + U_{spring}) \le W_{prof} + 0.5\%\,E_{entry}$, because the dampers only
      dissipate.
    - (c) Negative controls (rev. 3): the strut axis must fail (a). The edge normal only loses
      energy while traversing, so its control is the rest case instead: 0.16 m before the
      0.20 m face it must drift more than 0.05 m in 3 s. The support face drifts 0.
  - (rev. 3) Combination is `ContactSolve.solveCandidatesInto`, wherever this section says
    `WheelContact.combine`.

### 5.2 DriveBench probe `ContactEdgeProbe` (static, deterministic)
Setup:
- A one-corner `SuspensionState` on an anchored probe part, built through `SuspensionCornerInit`
  with the default tune ($r = 0.34$, $L = 0.42$, $m = 0.55$).
- The chassis is level and yaw-aligned with the fixture. `SuspensionRuntime.step` (real query
  order) is called once per pose.
- The probe track has its own floor: a 20 × 0.4 × 20 m `Block` with its top at $y = 0$.
- Origin height $y_o$ is above the floor. Static ride height is $y_o \approx 1.207$ m
  ($r + L - g/\omega_n^2 + m$).

| Fixture | Geometry (all `Block`, anchored, `CanCollide = true`) | Pass |
|---|---|---|
| **A, edges** | step 0.20 m high, 3.0 m long, 4.0 m wide; $y_o$ = 1.207 + 0.20; centre 0.16 m outside each edge, over the low floor | $\lvert\mathbf F\cdot\hat f\rvert \le 0.01\lvert\mathbf F\rvert$; $\mathbf F\cdot\hat u = F_z$ of the edge candidate with $w = 1$ *(baseline: fail, 0.47 ratio)* |
| **B, issue overlap** | block 1.18 m high, 3.0 m long, 4.0 m wide; face perpendicular to $\hat f$; centre 0.16 m outside the face; $y_o = 1.37$ | sphere skips the block; overlap `Possible` (`Observed` exact); centre ray misses (1.31 m reach < 1.37 m); **Airborne**, $F = 0$; never Supported on the block. Same as baseline (guard) |
| **B′, centre-ray recovery** | as B, with $y_o = 1.20$ | centre ray hits the floor at $h = 0.31$ m; Supported, $F > 0$. Same as baseline (guard for the ray path and its inside test) |
| **C, wall graze** | block 1.18 m; centre 0.33 m from the face; $y_o$ = 1.18 + 0.30; floor out of reach | sphere grazes the top edge with $c < 0.25$ → **Blocked**, $F = 0$ |
| **D, transitions** | fixture A geometry; sweep the centre from −0.50 to +0.50 m around each edge in 0.01 m steps, plus 0.300 / 0.305 / 0.310 / 0.315 / 0.320 m on both sides of $s^*$ at both edges | no longitudinal force; Supported wherever a surface is in reach; $\lvert\Delta F_z\rvert \le 0.05\,m_c g$ between adjacent samples outside the bump-stop zone *(baseline: fail, $c$-scaled drop at $s^*$)* |
| **E, overlap + separate floor** | block 1.18 m high, 3.0 m long, 0.5 m wide, inner face parallel to $\hat f$ at 0.20 m lateral from the wheel plane; $y_o = 1.207$ | sphere skips the block and hits the floor; Supported with $w = 1$; runtime overlap `Unchecked`, probe exact check `Observed`; $F_z$ within 1 % of the flat-floor value |

### 5.3 DriveBench maneuvers (added to the `scripts/drivebench.ps1` defaults and `MANEUVER_RUNNERS`)
`TestTrackBuilder` gains an `ObstacleLane` with four separate lanes:
- a 0.20 m × 3.0 m × 4.0 m plateau;
- a 0.30 m × 3.0 m × 4.0 m plateau;
- a 1.18 m × 1.0 m × 6.0 m wall;
- a flat control lane, with a virtual face at the same lane distance.

Gates are measured along the lane axis $\hat\ell$ from the obstacle's first face to the
front-axle midpoint:
- **Release gate R**, at −3.0 m (amended by #39 from −4.0 m to the value shipped in #30; see
  "Entry approach" below). A closed-loop throttle brings the car to the target at R, then sets
  throttle to 0. If the powertrain creeps at zero throttle, it also selects neutral and
  documents this.
- **Entry gate G**, at −2.0 m. Entry speed $v_G$ is measured here and must be within ±1 km/h of
  the target.
- The flat control uses the same virtual R and G. "Matched distance" means equal distance
  travelled past G.

Interaction is verified separately from the gates. A scenario counts as interacting when either
of these holds:
- (i) a corner is Supported or Blocked on the named obstacle `Instance` for at least 3 runtime
  steps; or
- (ii) the gap between the `#CollisionHull` oriented box and the obstacle face reaches 0.05 m or
  less (geometric test each `Heartbeat`).

| Scenario | Target $v_G$ | Pass (all also require interaction) |
|---|---|---|
| `FlatCoastControl` | 6 and 10 km/h | records the reference $v_{ctl}(x)$ |
| `ObstacleStepCoastLowSpeed` | 6 km/h, 0.20 m | $v(x) \le v_{ctl}(x) + 0.5$ km/h at matched distance until 2 m past the last face; peak horizontal speed ≤ $v_G$ + 0.5 km/h; $W_{sus,long} \le 50$ J *(baseline: fail)* |
| `ObstacleTallStepCoast` | 10 km/h, 0.30 m | same bounds while moving; a stop against the step is allowed; no Airborne corner while a surface is in reach (in reach = §5.2 rule, using the probe query) |
| `ObstacleWallCoast` | 5 km/h, 1.18 m | 0 Supported steps on the wall; height gain ≤ 0.10 m; stops (< 0.5 km/h) with no tunnelling; speed never exceeds $v_G$ + 0.3 km/h; $W_{sus,long} \le 50$ J |
| `ObstacleEdgeRest` | parked, front wheel centres 0.16 m past the 0.20 m trailing edge; zero input for 3 s | drift ≤ 0.05 m; peak speed ≤ 0.5 km/h *(baseline: fail expected)* |

- Every coast window must stay at or below 1 N·m·s of positive drive-torque impulse.
- All maneuvers keep the auditor invariants: no NaN, `maxGroundPenetrationM <= 0.18`,
  `maxVerticalVelMs <= 4.5`, `minUpY > 0.90`.
- Result strings print $v_G$, exit speed, $W_{sus}$, $W_{sus,long}$, $W_{tire}$, $W_{coll}$,
  $W_{coll,long}$, drive impulse and energy, and state counts.

#### Entry approach (#39)

A valid obstacle comparison needs a valid flat control and a valid obstacle entry. The ±1 km/h
limit at G holds for every run, the obstacle run and its control alike.

**Evidence.** On revisions ef0e912 and 8d1bc60 (`ObstacleEdgeManeuvers.luau` is the same in
both) six full serial runs entered below target every time and never above: 5 km/h at
3.93–4.59, 6 km/h at 4.76–5.56 and 10 km/h at 8.95–9.36 km/h (means −0.77, −0.84 and
−0.91 km/h). Four of them failed `FlatCoastControl`, `ObstacleStepCoastLowSpeed`,
`ObstacleTallStepCoast` or `ObstacleWallCoast` on the entry alone. In the same runs the excess
over the control stayed ≤ 0.18 km/h and the coast drive impulse at 0.00 N·m·s, so the post-entry
checks were not involved. Instrumented Studio runs located the cause in the test driver:
- The proportional hold `0.08·(v_t − v)`, capped at 0.3, needs a speed error to produce any
  throttle. It settled 0.4–0.6 km/h under the 5 and 6 km/h targets.
- With the car at rest 8 m before the face, the 5 m run-up ended while the throttle was still at
  its cap for 10 km/h (8.31 and 8.70 km/h at R).
- Below the clutch engagement speed (`clutchEngageSpeedMs` = 3.0 m/s) a throttle under about 0.05
  makes the drivetrain surge by about ±0.5 km/h between frames. A driver that holds a constant
  low speed therefore releases at a random point of that surge. A PI hold reproduced it
  (gates 4.17–5.82 km/h for 5 km/h). With zero throttle the coast is smooth.
- The 1 m coast from R to G costs 0.03–0.5 km/h, depending on the speed at release.

**Release gate.** The design above placed R at −4.0 m; #30 shipped −3.0 m. The 1 m coast already
reads 0.00 N·m·s of drive impulse in every run, and a 2 m coast would only add loss before G, so
the design is amended to the shipped −3.0 m.

**Approach** (`apps/demo-place/src/server/ObstacleApproach.luau`, test driver only). From rest,
the throttle tracks a reference that rises with constant acceleration along the lane and reaches
the target exactly at R. The car is still accelerating on a steady throttle when it is released,
so it never holds a low constant speed.
- Reference with $d$ metres left to R:
  $v_{ref}(d) = \min\left(v_t,\ \sqrt{\max(v_t^2 - 2 a_{ref} d,\ v_0^2)}\right)$, with
  $a_{ref}$ = 0.3 m/s² and floor $v_0$ = 0.5 m/s to start from rest.
- Rest position: front wheel centres $3.0 + v_t^2 / (2 a_{ref})$ m before the face, i.e. 6.22,
  7.63 and 15.86 m for 5, 6 and 10 km/h.
- PI on $e = v_{ref} - v$ (km/h): $u = \mathrm{clamp}(0.05\,e + I,\ 0,\ 0.4)$,
  $\dot I = 0.1\,e$, clamped to [0, 0.4]. $I$ grows only while $e \le 2$ km/h and $u$ is below
  the cap, and always unwinds while $e < 0$.
- At R the throttle is set to 0 and the contact audit starts; G is measured as before.
- Timeout 15 s from rest to G (10 s before). The longest approach, 10 km/h, takes about 9.5 s.

**Recording and verdict.** Every run reports, for itself and its control: target, rest distance,
signed lane speed at R and at G, the actual release distance, elapsed time, hold and coast step
counts, a timeout at R or at G, and a `t:v_ref:v:u` trace every 10 steps (in `metrics`). A run
whose own entry misses ±1 km/h or times out fails with `verdict=invalid-entry`. One whose
control does, or whose control has no samples, fails with `verdict=invalid-control`. Only a
valid pair reaches the post-entry checks (`verdict=behaviour` on failure). `FlatCoastControl`
fails on any invalid entry. No threshold, runtime force or post-entry limit changes, no speed
is granted at G, and failed runs are kept as evidence.

**Verification** (serial Studio runs, this driver, unchanged runtime and thresholds). Three
completed full runs passed 30/30, and isolated `FlatCoastControl`, `ObstacleStepCoastLowSpeed`,
`ObstacleTallStepCoast` and `ObstacleWallCoast` runs each passed. One more full run, and one
isolated run during tuning, ended in a Studio launch timeout (0/2 steps reported) and produced no
scenario result; they are kept as infrastructure failures. Over all 27 completed entries, flat
and obstacle: 5 km/h at 4.55–4.76, 6 km/h at 5.86–5.92 and 10 km/h at 10.12–10.28 km/h, a spread
of at most 0.21 km/h. Excess over the control stayed within −0.00 to 0.03 km/h and the coast drive
impulse at 0.00 N·m·s.

**Not covered.** §5.4 `ObstacleStepCoastMultiFps` is not implemented and is missing from the
`scripts/drivebench.ps1` defaults, so the 20 / 60 / 240 FPS comparison has no harness yet. It is
tracked in #45.

### 5.4 Measured frame-rate invariance (`ObstacleStepCoastMultiFps`, opt-in, not implemented)
The scenario runs `ObstacleStepCoastLowSpeed` three times, at client frame rates of 20, 60 and
240 FPS. The protocol below applies the review of the #45 proposal on PR #46. The scenario itself
is not implemented yet and stays tracked in #45: the qualification host does not reach 240 FPS.

#### Amendment 2 (#45): measured 120 FPS reference
This amendment supersedes the rest of §5.4 where they differ. It needs independent review before
code.

**Why.** The qualification host cannot qualify 240 FPS: with Studio's frame cap at 240 its best
wall median was 197.2 Hz (host evidence below). On 2026-12-12 the maintainer chose a **measured
120 FPS reference** instead of a host the project does not have. 240 FPS stays covered by Lune
`StepTraversal` at fixed 1/240 s steps (§5.1) and stays the goal in `AGENTS.md`. A measured 240 FPS
run is deferred, not dropped: the protocol takes the reference rate as a parameter, and a host
whose `natural` window qualifies 240 FPS can run it with 240 as the reference.

**Rates.** The scenario runs at 120 (reference), 60 and 20 FPS. Each rate comes from the client
`PreRender` floor of §5.4 (1/120 s, 1/60 s, 50 ms) and is judged only by its measured cadences.
- 120 FPS needs a host whose own cadence exceeds 120 Hz. On the qualification host that needs the
  maintainer's Studio frame cap raised (`FramerateCap` in `GlobalBasicSettings_13_Studio.xml`). The
  harness still never reads or writes settings. A host without it reports `unsupported-rate`.
- Under `Fixed` stepping, `deltaTimeSim` is a multiple of 1/240 s (§5.4), so a 1/120 s frame is
  expected to step 2/240 s. Hidden-mode `natural` windows at 140 Hz already measured a median
  `dtSim` of 2/240 s (host evidence, run 1).

**Probe windows.** `ClientFrameRateProbe` gains a `floor120` window (1/120 s floor, target 120),
run after `natural`. `rates-reached` requires 20, 60 and 120. `natural` keeps its 240 FPS check,
labelled informational: it is reported, never required.

**Run protocol.** Each run uses the `ObstacleStepCoastLowSpeed` setup: `EdgeStep20`, 6 km/h,
`ObstacleApproach` with no floor, so every rate starts from the same kind of entry.
- At R the client sets the rate's floor and starts the frame probe and the contact trace. Sampling
  ends 5 s after G, as in §5.3; then the floor is removed.
- The frame probe window, from R to the end, must be a valid measurement
  (`invalid-measurement`) and reach the run's rate (`unsupported-rate`), with the §5.4 rules.
- The entry must be valid (`invalid-entry`, §5.3).

**Contact trace (client, DriveBench only).** One sample per client frame:
- In `PreSimulation`: the front-axle distance past G, $x_k$ (the most forward front wheel centre,
  as in `ObstacleLaneProbe.frontWheelZ`), $\mathbf v_{com}\cdot\hat\ell$ from
  `AssemblyLinearVelocity`, `deltaTimeSim` and the accumulated simulation time $t_k$. The runtime
  classifies this same pose in the same event. Connection order does not matter, because physics
  has not stepped yet.
- In the next `Heartbeat`, after the runtime ran: for FL and FR, whether a candidate on
  `EdgeStep20` is Supported (the `ContactAudit` rule) and `normalForceN`; and
  $\sum_j F_{sus,j}\cdot\hat\ell$ over all corners, with
  $\mathbf F_{sus,j} = \hat s_j\,F_{z,j}$ (`contact.supportDirection` times `normalForceN`, in N,
  as `SuspensionRuntime` applies it).
- $W_{sus,long} = \sum_k \Delta t_k\,(\sum_j\mathbf F_{sus,j}\cdot\hat\ell)(\mathbf v_{com}\cdot\hat\ell)$,
  the suspension channel of §3.6. The full `ContactWorkLedger` stays a follow-up.

**Own checks, every run.** As `ObstacleStepCoastLowSpeed` without the flat control (a control at a
different rate would not isolate the frame rate): FL and FR each Supported on `EdgeStep20` for at
least 3 samples; no NaN; height gain ≤ 0.85 m; `minUpY > 0.90`; drive impulse ≤ 1 N·m·s; peak
horizontal speed ≤ $v_G$ + 0.5 km/h; $W_{sus,long} \le 50$ J. A failure is `behaviour`.

**Comparison with the reference** (60 and 20 FPS runs; limits unchanged from §5.4):
- Exit speed: signed lane speed at $x = 7.0$ m past G (2 m past the 3.0 m plateau's last face),
  linearly interpolated in both runs, within 0.5 km/h. If either run stops before 7.0 m, both are
  compared at the largest distance both reached, and that distance is reported.
- Peak FL/FR $F_z$ while Supported on `EdgeStep20`: within ±10 % of the reference.
- Onset and loss of Supported-on-`EdgeStep20`, per front corner, by the transition brackets of
  §5.4: within ±0.05 m. Time Supported, per front corner and segment: within ±10 %.
- **Undecidable positions at 20 FPS.** The runtime classifies contact once per client frame. At
  6 km/h a 20 FPS frame covers 0.083 m, so even identical physics leaves a 20 FPS offset interval
  of about 0.097 m against the 120 FPS reference, wider than the ±0.05 m window. A 20 FPS position
  result of `inconclusive` is therefore reported and does not fail the run. A position proven
  outside ±0.05 m (`behaviour`) still fails. At 60 FPS (0.028 m a frame, interval about 0.042 m) an
  `inconclusive` position fails as in §5.4. Time Supported has no such exception at any rate.

**Verdicts.** The reference run takes the first of `invalid-entry`, `invalid-measurement`,
`unsupported-rate`, `behaviour` or `pass`. If it does not pass, the other runs are still recorded,
but they are not compared and they fail with `invalid-reference`. Every other run takes, in this
order: `invalid-entry`, `invalid-measurement`, `unsupported-rate`, `behaviour` (own checks or a
comparison), `inconclusive` (except the 20 FPS position case above), `pass`. The scenario passes
only when all three runs pass. Every run's figures and brackets are reported, failed or not.

**Default run.** The scenario stays opt-in (`-Scenarios ObstacleStepCoastMultiFps`), because it
needs the raised frame cap. It joins the `scripts/drivebench.ps1` defaults only after three
consecutive passing runs on the qualification host, recorded in this section.

**Lune.** The verdict logic is pure (`apps/demo-place/src/server/MultiFpsVerdict.luau`), like
`FrameRateVerdict`, and Lune tests it with synthetic traces:
- identical traces pass;
- a 0.10 m onset shift at 60 FPS is `behaviour`;
- 20 FPS sampling of an identical trace is reported `inconclusive` and passes;
- a 0.6 km/h exit-speed difference is `behaviour`;
- a non-passing reference makes the others `invalid-reference`;
- a different transition count is `inconclusive`.

**Sources.**
- `RunService.PreSimulation`: fires every frame before the physics simulation; `deltaTimeSim` is
  the time the current frame steps the simulation, not accounting for physics throttling.
  `RunService.PreRender` fires every frame before rendering
  ([RunService](https://create.roblox.com/docs/reference/engine/classes/RunService#PreSimulation)).
- `os.clock()`: "elapsed time in seconds since an arbitrary baseline with sub-microsecond
  precision", unaffected by system clock adjustments
  ([os](https://create.roblox.com/docs/reference/engine/libraries/os#clock)).
- Client frame cap: "The default client frame rate cap is 60 FPS. However, users can raise their
  frame rate cap up to 240 FPS on Windows"
  ([Identify performance issues](https://create.roblox.com/docs/performance-optimization/identify#client-compute)).
  No scriptable property sets this cap: `UserGameSettings` documents none, and
  `RenderSettings.FrameRateManager` only scales render quality
  ([UserGameSettings](https://create.roblox.com/docs/reference/engine/classes/UserGameSettings),
  [FramerateManagerMode](https://create.roblox.com/docs/reference/engine/enums/FramerateManagerMode)).
- `Workspace.PhysicsSteppingMethod = Fixed` (set in `default.project.json`) advances every
  assembly at 240 Hz
  ([PhysicsSteppingMethod](https://create.roblox.com/docs/reference/engine/enums/PhysicsSteppingMethod)).

#### Rate measurement and qualification
`deltaTimeSim` is simulation time per frame. Its inverse is a **simulation cadence**, not a measured
frame rate, so each run also measures the client's own wall-clock cadence. Over the client window of
that run, with $N$ intervals $\Delta t_i$ between consecutive `PreRender` events (`os.clock`):

| Figure | Definition |
|---|---|
| Wall mean cadence | $N / \sum_i \Delta t_i$ (intervals per elapsed second) |
| Wall median cadence | $1 / \operatorname{median}(\Delta t_i)$ |
| Simulation cadence | $1 / \operatorname{median}(dtSim)$ over `PreSimulation` |
| Server (recorded only) | `Heartbeat` count per elapsed second, median `GetRealPhysicsFPS` |

- **Valid window:** at least one wall interval and one `dtSim` sample, positive medians, at least
  one server `Heartbeat`, and $\sum_i \Delta t_i$ covering at least 90 % of the client recording
  window (a client that stops rendering for part of the window is not measured). Otherwise the
  result is `invalid-measurement`.
- **Qualified rate:** a valid window in which all three client cadences are within ±10 % of the
  target. A nominal setting or a busy-wait length is never taken as the rate.
- **Measurement is not qualification.** A measurement that succeeds can still report
  `unsupported-rate`.
- 20 FPS is produced by a DriveBench-only client `PreRender` busy-wait to a 50 ms frame, and 60 FPS
  by the same wait to a 1/60 s frame. The wait is only a lower bound on the frame time, so each rate
  is still judged by its measured cadences. 240 FPS needs a host that already reaches it with no
  floor; the harness never changes the user's frame cap.

#### Run verdicts
A run passes only with none of these verdicts. Each rate keeps its own measured result.
- `invalid-entry`, `invalid-control`: as in §5.3.
- `invalid-measurement`, `unsupported-rate`: from the rules above. They fail the scenario; no skip.
- `inconclusive`: sampling uncertainty does not allow a decision. It does not pass.
- `behaviour`: a limit is exceeded.

The 240 FPS run is the reference and is mandatory for any qualification. Without it nothing
passes; a 20 vs 60 FPS comparison may be printed, labelled informational. Each run is compared with
the reference:
- exit speed at matched distance: ≤ 0.5 km/h difference;
- peak front-corner $F_z$ on the plateau: within ±10 %;
- the front-axle distance of each Supported-on-plateau onset and loss: within ±0.05 m;
- time Supported on the plateau: within ±10 %;
- $W_{sus,long} \le 50$ J in each run.

#### Transition brackets
Contact state is binary and sampled once per client frame, so a transition is only known to lie
between two samples. It is never interpolated or taken at a midpoint.
- Sample $k$ holds the front-axle distance $x_k$ at the `PreSimulation` pose the runtime
  classified, the accumulated simulation time $t_k$, and the state the runtime computed from that
  pose. All samples come from the client.
- Where the state differs between samples $k$ and $k+1$, the transition is bracketed by
  $[a, b] = [x_k, x_{k+1}]$. Report $a$, $b$ and the width $b - a$ for the run and the reference.
- The offset from the reference lies in $[a - b_{ref},\ b - a_{ref}]$. It passes if that whole
  interval is inside ±0.05 m, is `behaviour` if the whole interval is outside, and is
  `inconclusive` otherwise.
- Time Supported is bounded the same way: each Supported segment lasts at least from the first
  sample after its onset to the last sample before its loss, and at most from the last sample
  before its onset to the first sample after its loss. The interval of possible run/reference
  ratios is judged against 0.90–1.10 with the same three outcomes.
- A different number of transitions, or a segment already open at the first sample or still open at
  the last, is `inconclusive`. A change and its reversal between two samples cannot be observed.

At 6 km/h a 50 ms frame covers 0.083 m and a 240 FPS frame 0.007 m, so the offset interval of a
20 FPS run is about 0.090 m wide. It fits inside ±0.05 m only when the two bracket centres differ
by about 0.005 m or less: expect `inconclusive` at 20 FPS unless sampling becomes finer. The limit
stays ±0.05 m.

#### Default run
The scenario is opt-in. It joins the `scripts/drivebench.ps1` defaults only after the
qualification host reaches a qualified 240 FPS.

#### Diagnostic and host evidence
`ClientFrameRateProbe` (opt-in; `apps/demo-place/src/server/FrameRateProbe.luau`,
`FrameRateVerdict.luau`, `src/client/FrameProbe.luau`) applies the rate rules to four 3 s windows,
run in this order. Each target is judged **only in its own window**:

| Window | `PreRender` floor | Must qualify |
|---|---|---|
| `natural` | none | 240 FPS |
| `floor60` | 1/60 s | 60 FPS |
| `floor20` | 50 ms | 20 FPS |
| `recovery` | none | no target; it only has to be a valid measurement |

- **Amendment (review of PR #46).** The first protocol had no `floor60` window, so a host running a
  stable 240 FPS would never have measured 60 FPS in either no-floor window.
- The client accepts floors in $[0, 0.1]$ s, which holds 1/60 s and 50 ms. A window is a valid
  measurement only if the client reports back the requested floor.
- The probe passes when all four windows are present and valid measurements. A missing or partial
  window is `invalid-measurement`. It reports `qualification=rates-reached` only if all three targets
  qualified, otherwise `unsupported-rate`. `recovery` records the cadence after the floors are
  removed and never counts for or against a target.
- It reads settings and never writes them.
- The Lune tests feed the rules **synthetic** windows, including a stable 240 FPS host. They check
  the verdict logic only and are not evidence that any host reaches a rate; only the measured runs
  below are.

The busy-wait does not slow only the client: in a Studio playtest the server `Heartbeat` also drops
to about 20 Hz, so the server-side driver (`ObstacleApproach`, gate sampling) runs at that rate.
`deltaTimeSim` is quantized to 1/240 s under `Fixed` stepping (20 FPS window: 11/240–13/240 s).

**Qualification host, 2026-12-12, measured with the first three-window protocol** (revision 28a2454, `umbilical test --hidden`, Studio
`FramerateCap` = −1, read only). Cadences are wall mean / wall median / simulation, in Hz:

| Run | No floor | 50 ms floor | No floor again | Server `Heartbeat` | Result |
|---|---|---|---|---|---|
| 1 | 60.3 / 60.3 / 60.0 | 20.0 / 20.0 / 20.0 | 60.0 / 59.9 / 60.0 | 60.3 / 20.4 / 60.3 | 240 `unsupported-rate` |
| 2 | 60.0 / 60.1 / 60.0 | 20.0 / 20.0 / 20.0 | 57.7 / 60.2 / 60.0 | 60.3 / 20.4 / 58.0 | 240 `unsupported-rate` |

The third window of run 2 held one 0.138 s client frame; it stays within ±10 % of 60 FPS. 240 FPS
is not reachable on this host without raising the user's frame cap. An earlier `-Open` attempt ended
without a result (Umbilical could not connect) and counts as an infrastructure failure.

**Qualification host, 2026-12-12, measured with the four-window protocol** (revision 093f65a,
`umbilical test --hidden`, settings untouched), same units:

| Run | `natural` | `floor60` | `floor20` | `recovery` | Server `Heartbeat` | Result |
|---|---|---|---|---|---|---|
| 1 | 60.1 / 59.7 / 60.0 | 60.0 / 60.0 / 60.0 | 19.7 / 20.0 / 20.0 | 60.0 / 60.0 / 60.0 | 60.3 / 60.3 / 20.1 / 60.3 | 240 `unsupported-rate` |
| 2 | 60.1 / 60.1 / 60.0 | 57.6 / 60.0 / 60.0 | 20.0 / 20.0 / 20.0 | 60.0 / 60.0 / 60.0 | 60.3 / 58.0 / 20.4 / 60.3 | 240 `unsupported-rate` |

20 and 60 FPS qualified in their own windows in both runs. The `floor60` window of run 2 held one
0.138 s client frame and stays within ±10 %.

**Qualification host, 2026-12-12, frame cap raised for the test** (revision 19c2029, four-window
protocol). With the maintainer's approval, Studio's `FramerateCap` was set to 240 for these runs
and restored to −1 afterwards. In this Studio setup, raising it only in the Player's
`GlobalBasicSettings_13.xml` left every window at about 60 Hz; the runs below raised it in
`GlobalBasicSettings_13_Studio.xml`.
Host: Intel Core i7-3770 (8 threads), Intel HD Graphics 4000. Same units as above:

| Run | Studio window | Quality | `natural` | `recovery` | Result |
|---|---|---|---|---|---|
| 1 | hidden | automatic | 140.5 / 149.5 / 120.0 | 132.0 / 136.4 / 120.0 | 240 `unsupported-rate` |
| 2 | visible (`--show`) | automatic | 185.5 / 197.2 / 240.0 | 191.3 / 195.3 / 240.0 | 240 `unsupported-rate` |
| 3 | visible (`--show`) | level 1 | 134.4 / 140.6 / 120.0 | 137.6 / 141.7 / 120.0 | 240 `unsupported-rate` |
| 4 | visible (`--show`) | level 1 | 144.5 / 155.3 / 120.0 | 158.7 / 160.9 / 120.0 | 240 `unsupported-rate` |

20 FPS qualified in every run, and 60 FPS in runs 1, 3 and 4. In run 2, `floor60` measured a wall
mean of 52.5 Hz, below the 54 Hz floor (−10 %), and held a 0.172 s frame, so 60 FPS did not qualify
in that run. The best wall median, 197.2 Hz, is still below the 216 Hz floor (−10 %) for 240 FPS.
Runs 3 and 4, at graphics quality level 1, measured lower rates than run 2. The probe does not
identify the bottleneck. **None of these four runs produced the 240 FPS reference on this host.**
§5.4 stays unimplemented until a host with a qualified `natural` window at 240 FPS is available.
The limits and the mandatory reference stay unchanged.

**Must stay green with unchanged thresholds:** `SuspensionBumps`, `SuspensionSlope`,
`SuspensionDrop`, `HighDropNoPenetration`, `HighSpeedWallImpact`, `ObstacleCurbCheck`,
`ObstacleCoastNoBoost`, `WheelJitterCheck`, `RestStability`, `ProfilerSanity`, and the rest of the
default suite.

### 5.5 Docs updated by the implementation PR
- This spec: set `Status: Verified`.
- `shapecast-suspension.md` §3.2–3.3 and `collision-stability-auditor.md` §1/§3.2: point to §3.1
  and §3.3 here.
- Learning-0001: note the 0.5.3 regression of root cause 4.
- ADR-0002: add an amendment note covering `VectorForce` since 0.5.3, the strut-axis force and
  the explicit contact classes. No new ADR is needed, because this restores ADR-0002's model.
- Report the full `.\scripts\check.ps1` and `.\scripts\drivebench.ps1` results in the PR.
