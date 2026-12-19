> 📁 Research base — [index](../README.md) · Tires

# 8. Obstacle Contact, Visual Deformation, and Damage (Flat Tire, Running on the Rim)

## 8.1 Why a Single Ray Fails
A single raycast at the wheel center:
- **Drops into narrow potholes/gaps** that a real tire would bridge (the tire envelops them).
- **Slams into steps/curbs**: height changes instantaneously → infinite force spike → the car gets launched.
- **Cannot see obstacles ahead** of the wheel (the wheel clips into the curb).

## 8.2 Contact Techniques (Cheapest to Most Faithful)
| Technique | How | Cost | Notes |
|---|---|---|---|
| **1 ray** | Top of travel to full droop | 1 raycast | Smooth pavement only |
| **N rays** across the contact patch | 3–5 rays distributed along length ($\pm 0.7R$); effective height = weighted max | N raycasts | Good cost/benefit; *thread-safe* |
| **Spherecast** (radius = wheel $R$) | Sphere swept down the suspension axis | 1 cast | Catches steps ahead of contact; rounds sharp edges; *thread-safe* |
| **Cylinder Shapecast** | Cylindrical part matching wheel size | 1 cast | Most faithful; **not thread-safe** and **misses initial overlap** **[ROBLOX-DOCS]** → start the cast higher with a backoff |
| **2-cam envelope** (MF-Swift style) | Two elliptical "cams" in tandem compute effective road height and slope | 2+ casts | Rough-road tire literature **[TEXTBOOK]** (details in [`14-enveloping-and-rough-roads.md`](14-enveloping-and-rough-roads.md)) |

`RaycastParams.Margin` and `SizeGradient` (for shapecasts) were added in 2026; default is `Margin = 0` **[ROBLOX-DOCS, Shapecast]**.

**Recommendation [INFERENCE]:**
- **Spherecast** downward from wheel center (radius = wheel $R$, distance = travel + margin): *thread-safe*, so it works with `BindToSimulationParallel`.
- Contact normal = smoothed `RaycastResult.Normal` (short moving average) to avoid "bouncing" across mesh seams (*ghost seams*).

## 8.3 Tire as a Series Spring (Absorbs Impacts)
Between the rim and the road sits the tire spring ($C_z \approx 280$ kN/m in the reference dataset). On a curb strike, peak force is limited by the tire spring + bump stop rather than an instantaneous height step:
- Implement tire compression $\delta = \max(0, R_0 - d_{contato})$ and $F_z = C_z\delta + c_z\dot\delta$ (tire damping: 2,000 N·s/m in the reference dataset), in series with the suspension.
- RAGE has a flag with the same spirit: `HF_TYRES_CAN_CLIP` ("tires penetrate the ground through the sidewall, absorbing impacts") **[RAGE-DATA]**.

## 8.4 Rim Strike and Flat Tire
- **Sidewall height:** $h_{sw} = R_0 - R_{aro} = 0.344 - 0.2286 =$ **0.115 m** on the reference tire.
- If $\delta > h_{sw}\cdot k_{segura}$ ($\approx 0.8$): **rim strike** → much stiffer steel spring (×10–50) + chance of damage/puncture **[GAME MODEL]**.
- **Flat tire** (GTA 6 has tire shooting → car drops onto the rim and can flip, **[GUIDE]**):
| Parameter | Inflated Tire | Flat (riding on rim and shredded rubber) [GAME MODEL] |
|---|---|---|
| Effective radius | $R_0 - \delta/3$ | $\approx R_{aro} + 1$–$2$ cm |
| $C_z$ | 280 kN/m | Tire $\approx 0$; rigid rim |
| $\mu$ | tire's $\mu$ | 0.3–0.5 (rim / crushed rubber) **[UNVERIFIED]** |
| $C_{rr}$ | 0.01 | 0.1–0.3 (massive drag) |
| Cornering stiffness | 77 kN/rad | ÷5–10 → the car **pulls** toward the flat side |
- **High-speed blowout:** sudden radius drop → yaw toward the failed tire + drag → integrate with ESC/stability control ([`../08-brakes-and-electronics/01-brakes-abs-tcs-esc.md`](../08-brakes-and-electronics/01-brakes-abs-tcs-esc.md)).

## 8.5 Visual Tire Deformation (Visual Only — Never in Physics)
| Visual Effect | Driven By | How in Roblox |
|---|---|---|
| Bottom flattening (*squash*) | $\delta = F_z/C_z$ | Bones in a skinned `MeshPart` (ring of bones), shifting the bottom bones |
| Sidewall bulge | $\delta$ (and pressure) | Sidewall bones pushed outward |
| Lateral tread shear | $F_y$ / structural lateral stiffness | Shift bottom bones along the lateral axis |
| Longitudinal twist (*wind-up*) | $F_x$ | Relative tread/rim rotation |
| Standing wave / vibration | Very high speed | Sine noise (visual effect, not physics) |
**Architecture rules:**
- Bones and visuals do **not** have *simulation access*: write deformation values to **attributes** inside the simulation and apply them in `PreRender` / `RenderStepped` on the client **[ROBLOX-DOCS: BindToSimulation and attributes]**.
- Do **not** use `EditableMesh` per frame for tires: it is expensive, and *bones* handle it cleanly. The original draft (Part II §2.1) (unverified raw archive omitted from repository) reaches the same conclusion.
- Visual deformation cap: ~3–5 cm. Slight exaggeration feels good, while physical deflection stays in the simulation.
