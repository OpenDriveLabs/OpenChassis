> 📁 Research knowledge base — [index](../README.md) · Tires

# 12. Tires in GTA 6 and in public RAGE engine data (GTA V / RDR2)

> Strictly follows the rule in `00-methodology/confidence-badges-and-method.md`: **GTA 6 internal code and parameters are not public**. We separate official/press/guide statements about GTA 6 from the documented structure of the previous RAGE engine (GTA V / RDR2).

## 12.1 What is confirmed about tires in GTA 6
| Observed or stated evidence | Badge | Source (see `01-gta6-reference/01-official-facts.md` and `02-in-game-suspension.md`) |
|---|---|---|
| Ben Lyons (*Technical Director for Physics*, Rockstar North): driving for real at the Nürburgring taught *"what happens to them when things go wrong, like bursting tires and crashing"* | **[OFFICIAL]** | TechRadar interview (2026-11-24) |
| Rob Nelson: simulation rewritten from the ground up with finer control over **drivetrain, tires, suspension, and steering** | **[OFFICIAL]** | Dazed interview (reported by VGC) |
| *The Drive*: the starter Vapid Ganado has *"blatant lack of rear grip and tendency to pirouette"*; FWD minivan understeers; Pfister Growler has a responsive front end and high rear grip | **[PRESS]** | *The Drive* (2026-11-23) |
| *Digital Foundry*: *"rich surface deformation"* on the mud tracks at the **Thrillbilly Mud Club** | **[PRESS]** | *Digital Foundry* technical review |
| **Deep-lug off-road tires** at Wasteland Off-Road (Port Gellhorn) raise the *off-road rating* for mud events | **[GUIDE]** ×3 | Customization guides (Nov–Dec 2026) |
| **Wheel Kits / Stance** (Dropped / Cambered) at Vice Auto Customs alter camber and visual/physical stance | **[GUIDE]** | thegameswiki.com and gameplay videos |
| **Gunshot to a tire:** deflates down to the rim with sparks, pulls the steering, and makes high-speed rollovers easier | **[GUIDE]** | Launch-week damage test videos |

**What does NOT exist in public sources about GTA 6:** whether the game uses Pacejka, TMeasy, a brush model, or a proprietary lookup curve; nor whether continuous per-lap tire temperature or wear exists. Any claim of that sort on SEO blogs is **[UNVERIFIED]**.

---

## 12.2 How the RAGE engine models tires in `handling.meta` (GTA V / RDR2) [RAGE DATA]
Primary community source: GTAMods Wiki (`Handling.meta` and `Vehicles.meta`). Although GTA 6 rewrote the simulation, this table shows **which design degrees of freedom Rockstar historically exposes to *handling designers***:

| Parameter (`CHandlingData`) | Documented meaning in RAGE | Typical range in GTA V | Direct mapping to our engine (`TireParams`) |
|---|---|---|---|
| `fTractionCurveMax` | Maximum cornering grip multiplier | 1.8 – 3.0+ (internal RAGE scale, where >1g is common to compensate for cameras and arcade speeds) | `muPeak` (keep a realistic 0.8–1.3 if using 9.81 m/s² gravity, `00-methodology/units-and-conventions.md`) |
| `fTractionCurveMin` | Minimum grip once the tire is sliding/spinning | ~85–95% of `Max` (much lower on drift presets) | `muPeak * muSlideRatio` (`muSlideRatio` ∈ [0.75, 0.92]) |
| `fTractionCurveLateral` | Slip angle (degrees) at which the lateral peak occurs | 15° – 25° (wider than a real tire's 7–11°, making the game more forgiving on a gamepad!) | Controlled by the ratio $3\mu F_z / C_y$: lowering `corneringStiffness` widens $\alpha_{\text{peak}}$ (`03` §3.2) |
| `fTractionSpringDeltaMax` | Maximum lateral elastic tire deflection distance (m) before sliding | 0.10 – 0.15 m | Static/parked spring stiffness / relaxation length `relaxY` (`06` §6.2) |
| `fLowSpeedTractionLossMult` | Artificial low-speed traction loss to trigger dramatic launch *burnouts* | 0.0 (AWD/race) to 1.5+ (muscle cars) | Optional $\mu_x$ reduction multiplier when $V_x < 8\text{ m/s}$ and throttle > 80% **[GAME MODEL]** |
| `fCamberStiffnesss` *(sic, three `'s'` characters)* | Force pushing the vehicle toward the lean direction (motorcycle/camber) | 0.0 – 1.0 | Camber thrust (`05` §5.3 and `15` for motorcycles) |
| `fTractionBiasFront` | Grip split between front and rear axles (`0.5` = neutral; `0.48` = more rear grip) | 0.47 – 0.50 | Enables wider rear tires (distinct `tire` per axle in `VehicleConfig.wheels`) |
| `fTractionLossMult` | Sensitivity to grip loss on poor surfaces (dirty asphalt, dirt, grass) | ~1.0 (street), < 0.5 (off-road / rally) | Scales the penalty from the `TireType × Surface` table (`11` §11.4) |

## 12.3 Relevant RAGE flags and natives [RAGE DATA]
- **`HF_TYRES_CAN_CLIP`:** allows the sidewall to visually/physically penetrate short irregularities, absorbing curbs without launching the chassis (our equivalent: tire as spring $C_z$ + `Spherecast`, `08` §8.2–8.3).
- **`SET_DRIFT_TYRES_ENABLED(vehicle, true)`** (introduced in the *Los Santos Tuners* update for GTA Online): drops friction and reshapes the slip curve at runtime without swapping the vehicle — equivalent to pointing `w.tire` to the `Drift` preset (`11` §11.4).
- **`CF_HAS_BULLETPROOF_TYRES` / shop upgrade:** disables the transition into the blown-tire state (`10` §10.3).

## 12.4 Practical *game feel* lesson (Rockstar-style "simcade") [INFERENCE]
Looking at `fTractionCurveLateral` (15–25°) and `fLowSpeedTractionLossMult`:
1. A 100% textbook tire ($\alpha_{\text{peak}} \approx 8\text{–}10^\circ$) requires a **speed-sensitive steering filter** on a gamepad (`06-steering/01-geometry-and-power-steering.md` §1.5); without one, the player snaps to full lock and blows straight past into 30° of slip.
2. If even with filtering you want longer, friendlier drifts in a muscle car, reduce `corneringStiffness` by ~25% (widening the peak to ~13–15°) and apply a mild traction-loss *boost* in 1st gear only at full throttle — keeping braking and high-speed cornering 100% physical.
