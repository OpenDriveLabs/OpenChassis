> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# RAGE Engine (GTA V / RDR2) — Suspension Parameters and Flags

> Source: GTAMods Wiki, which documents GTA V data files. Official flag string names come from RDR2, which stores them as strings. https://gtamods.com/wiki/Handling.meta and https://gtamods.com/wiki/Vehicles.meta — **[RAGE-DATA]**. GTA 6 rewrote the simulation, so treat this as Rockstar's starting point rather than the final model.

### 3.1 `handling.meta` Suspension Parameters (Missing from Table 1.3 of the Original Draft)

| Parameter | Documented meaning | Suggested mapping to your system |
|---|---|---|
| `fSuspensionForce` | "1 / (Force × NumWheels) = Lower limit for zero force at full extension"; spring force | Spring stiffness (derive from natural frequency, Section 4) |
| `fSuspensionCompDamp` | Compression damping; "Bigger = stiffer" | `c_bump` |
| `fSuspensionReboundDamp` | Rebound damping | `c_rebound` |
| `fSuspensionUpperLimit` | How far the wheel travels upward from its default position | Compression (bump) travel |
| `fSuspensionLowerLimit` | How far the wheel travels downward | Extension (droop) travel |
| `fSuspensionRaise` | How much the suspension lifts the body; "−0.02 is plenty of drop" | Ride-height offset (Lowered/Raised kits) |
| `fSuspensionBiasFront` | Front/rear force split (>0.5 = stiffer front) | Stiffness distribution |
| `fAntiRollBarForce` | "Spring constant transmitted to the opposite wheel when under compression" | `k_arb` |
| `fAntiRollBarBiasFront` | Front/rear anti-roll bar split | Understeer/oversteer balance |
| `fRollCentreHeightFront/Rear` | Roll center height above the model base (m). Above the CG produces negative roll ("Tyrus Effect") | Lateral force application height |
| `fCamberStiffnesss` | "How much the vehicle is pushed towards its roll direction" (values outside 0–1 behave unrealistically) | Tire camber thrust |
| `fToeFront/Rear` (CCarHandlingData) | Toe angle; value = degrees/45 | Static toe |
| `fCamberFront/Rear` | Camber angle; value ≈ degrees/22.5. Suspension mods subtract 0.015 per 15 points when `FLAG_INCREASE_CAMBER_WITH_SUSPENSION_MOD` is set | Static camber + kit camber gain |
| `fCastor` | Caster; 0.01 = 1° | Caster |

### 3.2 Flags Defining Suspension *Types and Systems* in RAGE

| Flag | Documented description | Interpretation |
|---|---|---|
| `MF_AXLE_F_TORSION` / `MF_AXLE_R_TORSION` | No public description | Twist-beam axle or torsion-bar spring: **ambiguous** |
| `MF_AXLE_F_SOLID` / `MF_AXLE_R_SOLID` | No public description | Solid axle (coupled wheels) |
| `MF_AXLE_F_MCPHERSON` / `MF_AXLE_R_MCPHERSON` | No public description | MacPherson strut |
| `HF_SMOOTHED_COMPRESSION` | "Makes the suspension compression smoother" | Compression filter |
| `HF_TYRES_CAN_CLIP` | Tires penetrate the ground through the sidewall, absorbing impacts more smoothly | Tire as series spring (simplified enveloping) |
| `HF_OFFROAD_ABILITIES` / `_X2` | Gravity ×1.1 / ×1.2; X2 self-levels in mid-air | Off-road game-feel "trick" |
| `HF_ENABLE_LEAN` | Prevents roll in mid-air; used on ATVs | Mid-air attitude control |
| `HF_USE_EXTRA_SOFT_SURFACE_SUS` (RDR2) | "Affects how suspension handles abrupt changes in surface" | Suspension tuned for soft terrain |
| `CF_ALLOW_REDUCED_SUSPENSION_FORCE` | Enables "stance" via native `SET_REDUCED_SUSPENSION_FORCE` | Stance / lowering via reduced spring force |
| `CF_INCREASE_SUSPENSION_FORCE_WITH_SPEED` | Spring stiffens with speed ("bouncy suspension") | Cheap stand-in for downforce / progressive spring |
| `FLAG_HAS_LOWRIDER_HYDRAULICS` | Vehicle has lowrider hydraulics (added in b393) | Hydraulics with *hop* |
| `FLAG_HAS_LOWRIDER_DONK_HYDRAULICS` | "Cannot hop and only shifts in the direction the hydraulics are used" | Tilt/height-only hydraulics |
| `FLAG_DROP_SUSPENSION_WHEN_STOPPED` | "The vehicle has air suspension. Raises while driving and drops when stopped" | **Exact same behavior as GTA 6's Air Bag Suspension** |
| `FLAG_INCREASE_CAMBER_WITH_SUSPENSION_MOD` | Suspension kit increases camber | Lowering = negative camber (just like real life) |
| `FLAG_JUMPING_CAR` / `FLAG_HAS_JUMP_MOD` | Jumping car (handling-driven impulse) | Arcade feature; not real suspension |
| `FLAG_RENDER_WHEELS_WITH_ZERO_COMPRESSION` | Wheels visually locked at zero compression | Visuals decoupled from physics |
| `MF_HAS_TRACKS` | Tracks: bones `misc_a..d` act as wheels | Tracked vehicle |

**Motorcycle sub-data (`CBikeHandlingData`):** `fLeanFwdCOMMult`, `fLeanBakCOMMult`, `fMaxBankAngle`, `fWheelieBalancePoint`, `fStoppieBalancePoint`, `fRearBalanceMult`, `fFrontBalanceMult`. RAGE motorcycles are driven by **rider center-of-mass shifting + target lean angle**, not fork geometry.

### 3.3 Real GTA V / Online Values by Class (for Calibrating "Character")

| Vehicle (GTA Online) | Force | Comp | Rebound | Upper | Lower | ARB | Roll C. F/R |
|---|---|---|---|---|---|---|---|
| Grotti Turismo R (hypercar) | 2.6 | 1.3 | 2.3 | 0.05 | −0.10 | 0.73 | 0.13 / 0.13 |
| Lampadati Komoda (sports sedan) | 2.5 | 1.5 | 2.9 | 0.06 | −0.08 | 1.0 | 0.14 / 0.14 |
| Declasse Yosemite 1500 (pickup) | 1.55 | 0.85 | 1.0 | 0.21 | −0.17 | 0.7 | 0.27 / 0.28 |
| Declasse Lost Burrito (van, 2,500 kg) | 1.4 | 0.8 | 1.4 | 0.10 | −0.14 | 0.5 | 0.50 / 0.50 |

Source: gtadb.net (*Advanced Handling Data* pages for each vehicle) **[RAGE-DATA]**.

**Extractable patterns [INFERENCE]:**
- Rebound ≥ compression on every vehicle (1.0× to 1.9×), consistent with real cars.
- Sports cars: stiff spring (~2.5) and short travel (5–6 cm upward). Pickups: soft spring (~1.5) and **3–4× more travel** (21 cm).
- **Roll center is used as a "stability knob"**: sports cars run a low RC (0.13 m, more visible roll controlled by the anti-roll bar); vans and pickups run a high RC (0.27–0.50 m), preventing rollovers even with soft springs. This is the exact trick described in Section 3.3 of the original draft.
