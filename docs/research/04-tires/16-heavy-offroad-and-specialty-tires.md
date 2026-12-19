> 📁 Research knowledge base — [index](../README.md) · Tires

# 16. Heavy tires, dual wheels, monster trucks, agricultural, and aircraft tires

> Covers the specialty classes present in GTA 6 (`01-gta6-reference/02-in-game-suspension.md`, `03-suspension/02-suspension-catalog.md` sections A2 and I): trucks/buses, monster trucks, tractors, trail UTVs (*airing down*), and landing gear.

## 16.1 Trucks and buses (TBR — *Truck and Bus Radial*) [TEXTBOOK: Wong; Gillespie]
A typical commercial tire (`295/80 R22.5` or `315/80 R22.5`) operates in a very different regime than a passenger-car tire:
| Quantity | Passenger (`245/40 R18`) | Heavy truck (`295/80 R22.5`) | Dynamic effect |
|---|---|---|---|
| Inflation pressure | 2.2 – 2.5 bar (220–250 kPa) | **7.5 – 9.0 bar (750–900 kPa)** | High contact pressure → **lower peak $\mu$** (~0.65–0.80 dry, [TEXTBOOK: Gillespie ch. 3]) |
| Nominal load per tire ($F_{z0}$) | ~4.8 kN | **30 – 40 kN** (3–4 t per tire) | A loaded truck's braking distance is much longer than a sedan's! |
| Vertical stiffness ($C_z$) | ~280 kN/m | **800 – 1,100 kN/m** | Stiff sidewall (*all-steel* wire carcass) |
| Rolling resistance ($C_{rr}$) | 0.007 – 0.012 | **0.004 – 0.007** (EU 2020/740 C3 classes A–C) | Less hysteretic rubber to save diesel → lower wet grip |
| Rotational inertia ($I_w$) | ~1.0 kg·m² | **10 – 18 kg·m²** per wheel+tire assembly | Wheel takes longer to lock up and longer to spin back up under ABS |

### Physical effect of *Dual Tires*
On rear axles of trucks and cargo vans, **two tires are mounted side-by-side** on the same hub (spaced by $d_{\text{dual}} \approx 0.30\text{–}0.35\text{ m}$), rotating at the exact same angular speed $\Omega$:
1. **Yaw-resisting moment:** in a tight turn of radius $R$, the outer tire traces a longer arc than the inner tire, producing $\kappa_{\text{ext}} < 0$ and $\kappa_{\text{int}} > 0$ → a couple $M_{z,\text{dual}} \approx \frac{1}{2}K_{x\kappa}\frac{d_{\text{dual}}^2}{R}$ develops that **resists turning** (promotes understeer in tight maneuvers, especially on tandem-axle trucks, `03-suspension/02-suspension-catalog.md` section I) **[TEXTBOOK: Gillespie]**.
2. **Uneven load on crowned roads/rocks:** an obstacle beneath just one of the twins transfers up to 100% of the corner load onto a single tire. In Roblox, modeling a dual pair as 1 `WheelConfig` with $C_z \times 2$, $I_w \times 2$, $K \times 2$, and $F_{z0} \times 2$ handles 95% of cases at half the raycast cost **[GAME MODEL]**.

## 16.2 Monster trucks (*Terra / Flotation Tires*, 66"×43"×25") [OFFICIAL Monster Jam / TEXTBOOK]
- Standard Monster Jam dimensions: **66 in tall** ($D_0 = 1.676\text{ m} \Rightarrow R_0 = 0.838\text{ m}$), **43 in wide** ($b = 1.092\text{ m}$) on a 25 in rim ($R_{\text{rim}} = 0.318\text{ m}$, huge sidewall height of **$H_{sw} = 0.52\text{ m}$!**).
- Very low pressure: **~8–12 psi (55–85 kPa)** to float over dirt and act as a massive secondary suspension, yet weighing ~250–300 kg per wheel+tire assembly ($I_w \approx 60\text{–}90\text{ kg·m}^2$!).
- **Gyroscopic and airborne reaction effect:** accelerating or braking those 4 huge wheels mid-jump applies visible pitch torque to the chassis ($\Delta L = 4 I_w \Delta\Omega$ → pitches the nose up or down in the air, the classic monster-truck and motocross stunt mechanic!) **[TEXTBOOK / rigid-body physics]**. In Roblox, because the wheels are not separate rigid bodies, apply $-\sum \hat e_{y,\text{wheel}}\cdot(T_{\text{drive}} - T_{\text{brake}})$ to the chassis torque when `not c.hit` for 100% physical mid-air attitude control!

## 16.3 Off-road deflation (*Airing Down*) [TEXTBOOK: Wong ch. 2]
Lowering a 4x4's pressure from 2.4 bar (35 psi) to **0.8–1.2 bar (12–18 psi)** (with *beadlocks* to prevent debeading):
- With $F_z \approx p\cdot A_{\text{patch}}$, halving $p$ **doubles the contact area** (mainly lengthening $2a$, not width).
- In sand and mud (Bekker, `07` §7.4), lower ground pressure drastically cuts sinkage $z \propto p^{1/n}$, halving compaction resistance and multiplying net traction (*drawbar pull*).
- Real asphalt penalty: soft sidewall ($K_{y\alpha}$ drops, `19` §19.1), rapid heating, and *rim strike* risk (`08` §8.4). Makes an excellent tactical garage/vehicle-menu mechanic in-game **[GAME MODEL]**.

## 16.4 Agricultural tires (tractors) and aircraft (landing gear)
- **Agricultural (*R-1 lugged*, low-pressure bias-ply/radial):** in agricultural soil, Wismer & Luth (1973, ASAE) parameterize net traction using the **mobility number** $B_n = \frac{CI\cdot b\cdot d}{F_z}\left(\frac{1 + 5\delta/h}{1 + 3b/d}\right)$, where $CI$ is the soil *cone index* **[TEXTBOOK: Wong ch. 2]**. For games: tractors have high $\mu_{\text{mud/dirt}}$, low top speed, and an unsuspended pivoting front axle (`03-suspension/02-suspension-catalog.md` A7).
- **Aircraft landing gear (`01-gta6-reference/01-official-facts.md`):** at runway *touchdown*, the wheel is at $\Omega = 0$ while $V_x \approx 60\text{–}80\text{ m/s}$ ($\kappa = -1$). Over ~0.1–0.2 s a violent *spin-up* occurs with a peak longitudinal drag spike and a puff of white smoke before free rolling begins — our substepped `WheelStep` reproduces both that pulse and the smoke (`17`) with zero special-case rules!
