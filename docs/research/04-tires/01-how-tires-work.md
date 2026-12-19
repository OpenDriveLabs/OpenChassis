> 📁 Research base — [index](../README.md) · Tires

# 1. How a Tire Actually Works (Rubber Physics)

## 1.1 Structure of a Radial Passenger Tire [TEXTBOOK]
| Component | Material | Physical Function | What It Means in Simulation |
|---|---|---|---|
| **Tread** | Rubber (silica/carbon-black compounds) + grooves | Generates friction; grooves evacuate water | $\mu$, water sensitivity, wear, surface temperature |
| **Belts** | Angled steel cords | Make the tread stiff in-plane, yet flexible out-of-plane | High longitudinal stiffness; the tread behaves like a "ring" |
| **Carcass (*ply*)** | Radial textile cords | Structure that contains inflation pressure | Vertical and lateral stiffness |
| **Sidewall** | Rubber + carcass | Flexes; accounts for most of the lateral deformation | Lateral stiffness, relaxation, visual tire flex |
| **Bead** | Steel wire | Clamps the tire onto the rim | A deflated tire can unbead (unseat) |
| **Pressurized air** | — | **Carries most of the load** | Vertical stiffness increases with pressure |

**Core idea:** the rim hangs from the upper portion of the carcass, which is tensioned by inflation pressure; it does not rest on the rubber underneath. When the tire is loaded, the bottom flattens to form the **contact patch**, and carcass tension at the bottom drops. Order of magnitude: load ≈ pressure × contact area, plus a structural contribution **[TEXTBOOK]**.

Verified example: a passenger tire at 2.2 bar (220 kPa) under a 4,000 N load has a contact area ≈ 4000/220000 = **0.018 m² ≈ 180 cm²** (about the size of an open hand), neglecting the structural share.

## 1.2 Where Rubber Friction Comes From [TEXTBOOK: Pacejka ch. 1, Wong ch. 1]
1. **Adhesion:** temporary molecular bonds between rubber and asphalt. Dominates on dry, smooth pavement; drops sharply with water.
2. **Hysteresis (deformation):** rubber deforms over road asperities and returns less energy than it absorbed (it is viscoelastic). Dominates on wet and rough asphalt. That is why high-macrotexture pavement retains grip in the wet.
3. **Cohesion/wear:** tearing away of material (rubber laid down on the track, tire smoke).

**Consequences every game model must imitate:**
| Real Phenomenon | Cause | Where It Lives in This Base |
|---|---|---|
| Force grows linearly with slip, then **saturates** | Part of the contact patch sticks and part slides | [`03-force-models.md`](03-force-models.md) |
| Peak occurs before full sliding, then force **drops** | Kinetic friction in pure sliding is lower | [`03`](03-force-models.md) (MF D/E factors; TMeasy FM > FS) |
| $\mu$ **decreases** as vertical load increases | Higher contact pressure lowers adhesion efficiency | [`05-load-pressure-camber-temperature.md`](05-load-pressure-camber-temperature.md) |
| Lateral and longitudinal forces **compete** | The same friction budget is shared between both directions | [`04-combined-slip.md`](04-combined-slip.md) |
| Force **takes time** to build up | The carcass must deform first (relaxation) | [`06-transient-and-low-speed.md`](06-transient-and-low-speed.md) |
| Grip depends on temperature | Rubber viscoelasticity is temperature-dependent | [`05`](05-load-pressure-camber-temperature.md) |
| Wet grip drops and hydroplaning can occur | A water film separates rubber from asphalt | [`07-rolling-resistance-surfaces-water.md`](07-rolling-resistance-surfaces-water.md) |

## 1.3 The Contact Patch: Adhesion + Sliding (Why "Slip" Exists)
Even driving straight ahead, a tire transmitting force **slips slightly**:
- At the **front** of the contact patch, rubber enters undeformed and sticks to the ground (**adhesion zone**).
- As it travels rearward through the contact patch, the rubber is increasingly sheared, and the local force rises.
- When local shear stress exceeds the available friction ($\mu \cdot p$, where $p$ is local contact pressure), the rubber **slides** (**sliding zone**, at the rear of the contact patch).
- More slip → the sliding zone grows forward → **saturation**. When the entire contact patch slides, you are at the limit (the tire squeals).

This is the **brush model**, the physical foundation behind game tire models ([`03`](03-force-models.md)).

## 1.4 Vertical Stiffness and Effective Radius
- **Vertical stiffness** $C_z$: typically 150–350 kN/m for passenger tires **[TEXTBOOK]**. Real data: **245/40 R18 = 280.8 kN/m** (Project Chrono PAC2002 file, `data/vehicle/sedan/tire/Sedan_Pac02Tire.tir`).
- **Deflection:** $\delta = F_z/C_z$ (e.g., 4,850 N / 280,835 N/m = **17.3 mm**).
- **Loaded radius** $R_l = R_0 - \delta$.
- **Effective rolling radius** (which relates $\Omega$ to forward speed): $R_e \approx R_0 - \delta/3$ **[TEXTBOOK, Pacejka]**. It lies between the unloaded and loaded radii because the belt-stiffened tread does not compress circumferentially as it passes through the contact patch.

## 1.5 Reference Values (Sport Passenger Tire, 245/40 R18, 4,850 N Load)
> 🔧 **v3 correction (2026-12-18):** the values below were recalculated with the validated Magic Formula port ([`../validation/mf61.js`](../validation/mf61.js), see [`19-mf61-pressure-study-and-validation.md`](19-mf61-pressure-study-and-validation.md)). The previous version ignored the file's **LFZO = 0.81** scaling factor (effective nominal load $F_{z0}' = 0.81 \times 4850 = 3928.5$ N), which Chrono itself applies (`ChPac02Tire.cpp`, `Fz0_prime = FNOMIN * LFZO`), and used $\alpha$ instead of $\tan\alpha$. **[CALCULATION]**

Computed with Chrono's public PAC2002 coefficients (see [`03`](03-force-models.md) and [`19`](19-mf61-pressure-study-and-validation.md)):
| Quantity | Value |
|---|---|
| Cornering stiffness $K_{y\alpha}$ (initial slope of $F_y$ vs. $\alpha$) | **76.96 kN/rad** (1.34 kN/°) |
| Longitudinal slip stiffness $K_{x\kappa}$ | **114.3 kN** per unit slip |
| Lateral peak | **4.71 kN ($\mu \approx 0.97$) at $\alpha \approx 10.6°$** on the $\alpha > 0$ side; **5.05 kN ($\mu \approx 1.04$) at $\alpha \approx -11.8°$** on the opposite side (conicity/ply-steer asymmetry, $S_{Vy}$ term); $D_y/F_z$ = 1.007 |
| Longitudinal peak | **$\mu \approx 1.135$** at **$\kappa \approx 0.142$** (14.2%) |
| $F_x$ at $\kappa = 1.0$ (heavy wheelspin) | 3,966 N ($\mu \approx 0.82$): post-peak drop |
| Lateral relaxation length $\sigma_\alpha$ | ≈ **0.54 m** (PTY1/PTY2, with LFZO) |
| Longitudinal relaxation length $\sigma_\kappa$ | ≈ **1.00 m** (PTX1/PTX2/PTX3, with LFZO) |
| Unloaded / rim radius | 0.344 m / 0.2286 m |

> ⚠️ The coefficients come from a Chrono sample file (ADAMS/TNO PAC2002 format). They represent a coherent, public dataset—**not** a certified measurement of a specific commercial tire.
