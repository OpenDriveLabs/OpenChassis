> 📁 Research base — [index](../README.md) · Tires

# 10. Real Carcass Constructions: Bias-Ply, Radial, Run-Flat, and Airless (NPT)

## 10.1 Why Construction Changes Handling [TEXTBOOK: Pacejka ch. 1; Wong ch. 1; Gillespie ch. 10]
Even before rubber compound enters the picture, internal ply and belt architecture dictates **how the contact patch deforms under lateral and vertical loads**:

| Construction | Ply Architecture | Cornering Stiffness $K_{y\alpha}$ | Peak $\alpha_{pico}$ | Rolling Resistance $C_{rr}$ | Where It Appears |
|---|---|---|---|---|---|
| **Bias-ply** | Textile plies crossed at ~30–40° bead-to-bead, no steel belt | **Low** (~0.6–0.75× radial) | **Broad** (10–15°), progressive drop-off | High (~1.3–1.6× radial) | 1960s–70s muscle cars, classics, tractors, drag racing (*wrinkle-wall*) |
| **Bias-belted** | Bias carcass + circumferential fiberglass/rayon belt | Intermediate | Intermediate | Intermediate | 1970s transition (*Polyglas*), some cruiser motorcycles |
| **Radial** | Carcass plies at 90° (radial) + nearly circumferential steel belts (~15–25°) | **High** (1.0× reference) | **Narrower** (6–11°), crisp response | **Low** (1.0× reference) | Nearly 100% of modern passenger cars and trucks |
| **Self-supporting run-flat (SSR / EMT / RFT)** | Radial with **rigid crescent-shaped rubber sidewall inserts** + reinforced bead | **High** (+10–20% sidewall) | Similar to radial, harsher breakaway | Slightly higher (+5–15%) | Modern sedans/sports cars without a spare (BMW, Corvette), armored vehicles |
| **Support-ring run-flat (PAX / *support ring*)** | Similar to inflated radial; a rigid rim ring carries the tread when deflated | Equal to radial when inflated | Equal to radial when inflated | Equal to radial | Police/VIP armored vehicles, military (HMMWV with run-flat insert) |
| **Non-pneumatic / airless (NPT)** | Outer polyurethane *shear beam* ring + flexible spokes in tension | High and tunable independently of $C_z$ | Short; low damping without thick rubber | Low to medium | Michelin *Tweel* (UTVs, mowers), *Uptis* prototype, rovers |
| **Solid / cushion** | Solid vulcanized rubber ring pressed onto the rim | Very stiff vertically ($C_z \ge 1\text{ MN/m}$) | Poor impact damping | High at speed | Forklifts, low-speed industrial trailers |

## 10.2 Bias-Ply vs. Radial: The "Secret" Behind Classic Cars [TEXTBOOK: Gillespie ch. 10]
In a **bias-ply** tire, the sidewall and tread share the same crossed plies:
- When the sidewall flexes in a corner, **it twists the tread itself**, lifting part of the inside shoulder (*tread squirm*) → lower $K_{y\alpha}$, higher $\sigma_\alpha$, and slip that starts early yet telegraphs heavily before spinning out.
- Sensitive to longitudinal road grooves (*tramlining* / *wander*) and builds heat faster on highways (higher $C_{rr}$).
- In a **radial**, the radial carcass hinges softly while the **steel belt** keeps the tread flat on the road: the car responds with half the steering angle, yet forgives less once far past the peak.
- **In GTA 6 [GUIDE / INFERENCE]:** classic cars (e.g., '77 Manana, vintage muscle cars) immediately gain distinct character simply by scaling `corneringStiffness` to ~0.65×, raising `relaxY` to ~1.3×, and setting `muPeak` to ~0.82–0.88—no special code required.

## 10.3 Run-Flat and "Bulletproof" Tires [TEXTBOOK / GAME MODEL]
- **Civilian run-flat (ISO 16992):** rated to run at zero gauge pressure ($p_g = 0$) typically for **80 km at up to 80 km/h** (`50 mi @ 50 mph`) **[STANDARD: ISO 16992]**.
- At $p_g = 0$ on a self-supporting run-flat:
  - The car does **not** drop onto the metal rim: loaded radius falls only ~35–50% of $H_{sw}$, carried by the reinforced sidewall.
  - $C_z$ drops to ~35–50% of inflated stiffness (the structure now carries 100% of the load, vs. ~15–20% in a standard tire, [`01`](01-how-tires-work.md) §1.1), and hysteresis heats the sidewall rapidly above 80–100 km/h.
- **Military / armored with internal ring (*beadlock + run-flat ring*):** the bead is bolted down (*beadlock*, cannot unseat) and the inner ring survives severe impacts.
- **Game translation (three clear ballistic/puncture damage tiers, complementing [`08`](08-contact-deformation-damage.md) §8.4) [GAME MODEL]:**
  1. **Standard flat:** $R_e \to R_{aro} + 0.015\text{ m}$, $\mu \to 0.35$, $C_{rr} \times 15$, rim sparks.
  2. **Flat run-flat (mid-tier upgrade):** $R_e \to R_0 - 0.5 H_{sw}$, $\mu \to 0.70\mu_0$, $C_{rr} \times 3$, degrades after $N$ km at high speed.
  3. **Bulletproof / NPT (top-tier upgrade like GTA Online `CF_HAS_BULLETPROOF_TYRES`):** ignores ballistic punctures; only loses the wheel in extreme structural collisions.

## 10.4 Non-Pneumatic Tires (NPT — *Tweel* / *Uptis*) [TEXTBOOK: Rhyne & Cron, *Tire Science and Technology*, 2006]
Rhyne & Cron (Michelin engineers) showed that a pneumatic tire inevitably couples contact pressure and vertical stiffness. An NPT decouples them using an **annular shear beam**:
- The upper spokes work **in tension** (the lower spokes buckle without carrying load—exact same load path as cords in an air-filled tire!).
- Physical advantage: combines high lateral stiffness with a compliant vertical ride, **immune to punctures**. Current real-world limitations: spoke vibration and noise above ~100–130 km/h and polyurethane heat dissipation.
