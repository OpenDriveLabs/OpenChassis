> 📁 Research knowledge base — [index](../README.md) · Tires

# 11. Complete catalog of tire categories and compounds

> Expands on the 5 archetypes summarized in `03` §3.6, detailing the real physical mechanism behind each category and how to parameterize it on top of the `Brush` / `TMeasy` model and the surface lookup matrix (`07` §7.2).

## 11.1 Asphalt, track, and street tires [TEXTBOOK: Pacejka; Haney, *The Racing & High-Performance Tire*]

| Category | Compound and tread pattern | Typical $\mu_{\text{dry}}$ | Relative $\mu_{\text{wet}}$ | Thermal behavior and limit |
|---|---|---|---|---|
| **Eco / Touring** | High silica content, deep grooves (7–8 mm), soft tread blocks | 0.88–0.98 | Good (0.70–0.80×) | Low $C_{rr}$ (EU class A–B, ≤ 0.0077); early, progressive understeer |
| **Sport Summer (UHP)** | More hysteretic compound, wide and stiff shoulders | 1.00–1.15 | Good (drains well down to half-tread) | Baseline reference in this knowledge base (`Sedan_Pac02Tire`, $\mu_x = 1.135$, $\mu_y \approx 1.01$) |
| **Semi-slick (*Track Day* / 200 TW)** | Minimal grooves (*void ratio* ~15–20%), soft rubber | 1.15–1.30 | Poor in standing water (hydroplanes early) | Requires mild warm-up; ideal for street *Pro Builds* |
| **Racing slick (GT / F1)** | 0% grooves (100% net contact area), optimal temperature 80–110 °C | **1.4–1.8+** (up to >2.0 in F1 with soft compounds, [TEXTBOOK]) | **Very poor** (~0.2–0.3 on a flooded track) | Very slippery when cold; suffers *graining* (cold surface tearing) and *blistering* (internal bubbles from overheating) |
| **Racing wet (*Wet Race*)** | Very soft rubber (35–55 °C window) + deep channels evacuating tens of L/s | ~1.0–1.1 (overheats and melts in the dry!) | **High** (0.85–0.95× its own peak) | Degrades rapidly if the track dries out |
| **Drift / *Low-Grip*** | Intentionally hard or over-inflated compound (3.0–4.0 bar) | 0.65–0.78 | Low | Gentle post-peak drop-off (`muSlideRatio` ≈ 0.88–0.92) to keep 30–50° drift angles controllable **[GAME MODEL]** |
| **Temporary spare (*Space-Saver / Donut*)** | Narrow (e.g., `125/70 R17`), high pressure (~4.2 bar / 60 psi), rated up to 80 km/h | 0.70–0.80 | Weak | Much lower $K_{y\alpha}$ at a single wheel → braking and cornering **asymmetry** |

## 11.2 Cold weather, snow, and ice [TEXTBOOK / STANDARD: UNECE R117 — 3PMSF symbol]
- **All-Season:** intermediate compromise; stiffens below ~0 °C less than a summer tire (whose glass transition temperature $T_g$ makes the rubber "plastic" in cold weather).
- **Winter / Snow (*3PMSF — Three-Peak Mountain Snowflake*):** low-$T_g$ rubber compound + thousands of ***sipes*** that form biting edges and trap snow inside the grooves (snow-on-snow friction > rubber-on-snow friction). On packed snow, $\mu$ increases from ~0.20 (summer) to **~0.35–0.45** **[TEXTBOOK, order of magnitude]**.
- **Metal-studded (*Studded*):** tungsten-carbide pins bite into **ice**, raising $\mu_{\text{ice}}$ from ~0.10 to **~0.25–0.35**, at the cost of reduced grip and higher noise on dry asphalt **[TEXTBOOK]**.

## 11.3 Off-road, mud, sand, and drag racing [TEXTBOOK: Wong ch. 2; Haney]
| Category | Physical geometry | Where it wins | Where it loses |
|---|---|---|---|
| **All-Terrain (A/T)** | *Void ratio* ~35–40%, notched shoulders, sipes | Dirt, gravel, mixed trails | Asphalt −5 to −10% $\mu$; higher noise and $C_{rr}$ |
| **Mud-Terrain (M/T)** | Deep lugs (14–18 mm), *void ratio* ~45–55% for **centrifugal self-cleaning** of mud | Mud and soft soil: shears the ground beneath the slippery top layer (Bekker/Mohr-Coulomb cohesive thrust $cA$, `07` §7.4) | Dry/wet asphalt (−15 to −25% $\mu$; blocks flex → low $K_{y\alpha}$); high $C_{rr}$ |
| **Sand / *Paddle Tire*** | Very flexible carcass (or transverse paddles on dune buggies/dirt bikes) | Loose sand: floats without digging in (smooth/balloon front + paddle drive rear) | Unusable on asphalt (paddles vibrate and tear off) |
| **Drag Radial / *Wrinkle-Wall Slick*** | Ultra-thin **bias-ply** sidewall at 0.4–0.8 bar (6–12 psi) | On launch, the sidewall **wrinkles**, absorbing the *transbrake* shock like a torsional spring and lengthening the contact patch; at high speed the radius **grows 5–10% from centrifugal force**, effectively lengthening the final drive ratio! | Minimal lateral stability (the car "sways" downrange at >250 km/h) |
| **Stance (*Stretched*) / *Whitewall* Lowrider** | Narrow tire stretched onto a wide rim (e.g., 215 on a 9.5" rim) or classic bias-ply whitewall | Crisp initial response (sidewall pre-tensioned by the *stretch*), cultural styling | Little sidewall travel (lower effective $H_{sw}$ → easy *rim strike*, risk of debeading against curbs) |

## 11.4 Suggested game multipliers over the `Sedan` preset [GAME MODEL]
Instead of maintaining 12 separate `.tir` files, apply multipliers over the baseline tire + a `TireType × Surface` matrix:
| Tire Preset | `muPeak` (asphalt) | `K_yα` mult. | `muSlideRatio` | Mud/Dirt mult. (`07`) | Snow/Ice mult. (`07`) | `C_rr` mult. |
|---|---|---|---|---|---|---|
| **Street / UHP** (default) | 1.00× | 1.00× | 0.80 | 1.00× | 1.00× | 1.0× |
| **Semi-slick / Track** | 1.18× | 1.25× | 0.76 | 0.75× | 0.50× | 1.1× |
| **Vintage / Muscle Bias-Ply** | 0.82× | 0.65× | 0.85 | 0.95× | 0.90× | 1.4× |
| **Drift (*Low-Grip*)** | 0.68× | 0.85× | 0.90 | 0.85× | 0.85× | 0.9× |
| **All-Terrain (A/T)** | 0.90× | 0.80× | 0.86 | 1.35× | 1.25× | 1.4× |
| **Mud-Terrain (M/T)** | 0.80× | 0.70× | 0.88 | **1.80×** | 1.20× | 1.9× |
| **Winter / Studded** | 0.82× | 0.72× | 0.86 | 1.20× | **2.20×** | 1.3× |

> Note: in the matrix above, make sure the final product $\mu_{\text{eff}}$ on mud/snow remains physically plausible (e.g., M/T in mud $1.07 \times 0.40 \times 0.80 \times 1.80 \approx 0.62$, versus $0.43$ for a street tire).
