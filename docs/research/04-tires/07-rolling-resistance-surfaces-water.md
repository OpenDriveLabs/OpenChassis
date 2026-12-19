> 📁 Research base — [index](../README.md) · Tires

# 7. Rolling Resistance, Surfaces, Water, and Deformable Terrain

## 7.1 Rolling Resistance
$$F_{rr} = C_{rr}\,F_z\qquad(\text{or torque } T_{rr} = C_{rr}F_z R_e \text{ at the wheel})$$
**EU tire label classes** (Reg. (EU) 2020/740, Annex I, C1/passenger tires, coefficient in N/kN = ‰) **[STANDARD]**:
| Class | $C_{rr}$ (N/kN) | $C_{rr}$ |
|---|---|---|
| A | ≤ 6.5 | ≤ 0.0065 |
| B | 6.6–7.7 | 0.0066–0.0077 |
| C | 7.8–9.0 | 0.0078–0.0090 |
| D | 9.1–10.5 | 0.0091–0.0105 |
| E | ≥ 10.6 | ≥ 0.0106 |
Source: Regulation (EU) 2020/740, Annex I, Part A (classes A–E verified for C1 tires).
- Chrono (TMeasy, sedan) uses **0.015**: a conservative simulation value.
- **Speed dependence:** SAE J2452 uses the form $F_{rr} = p^{\alpha}F_z^{\beta}(a + bV + cV^2)$, which increases with speed and drops with inflation pressure **[STANDARD, form; coefficients not gathered here]**.
- **In Roblox:** apply as a wheel torque opposing $\Omega$ and fade it out below ~0.5 m/s (otherwise it oscillates when stopping).

## 7.2 Friction by Surface (Textbook Ranges) [TEXTBOOK: Wong, *Theory of Ground Vehicles*, Tab. 1.3 — verify edition]
| Surface | Peak $\mu$ | Sliding $\mu$ |
|---|---|---|
| Dry asphalt/concrete | 0.8–0.9 | 0.75 |
| Wet concrete | 0.8 | 0.7 |
| Wet asphalt | 0.5–0.7 | 0.45–0.6 |
| Gravel | 0.6 | 0.55 |
| Dry earth | 0.68 | 0.65 |
| Wet earth | 0.55 | 0.4–0.5 |
| Packed snow | 0.2 | 0.15 |
| Ice | 0.1 | 0.07 |
> Wong's values apply to generic passenger/truck tires. Modern sport tires exceed 1.0 in the dry (e.g., reference MF in v3, $\mu_x = 1.135$).

**Mapping to Roblox materials [GAME MODEL]:** use **multipliers** on tire $\mu$ (1.0 = dry asphalt), not absolute $\mu$:
| `Enum.Material` | $\mu$ Multiplier | $C_{rr}$ Multiplier | Notes |
|---|---|---|---|
| Asphalt, Concrete, Pavement | 1.00 | 1.0 | Reference |
| Slate, Rock, Basalt | 0.90 | 1.1 | |
| Brick, Cobblestone | 0.85 | 1.3 | Vibration (vertical noise) |
| Pebble, Gravel (if present) | 0.65 | 2.5 | Off-road tire gains relative advantage |
| Ground, Mud | 0.55 / 0.40 | 4 / 8 | Sinkage (7.4) |
| Grass, LeafyGrass | 0.55 | 3 | Slippery under braking |
| Sand | 0.50 | 6 | Sinks; 4x4 has an advantage |
| Snow | 0.25 | 3 | |
| Ice, Glacier | 0.10 | 1 | |
| Metal, DiamondPlate | 0.70 | 1 | Wet: much worse |
| WoodPlanks | 0.60 | 1.2 | |
Tune by **tire type** (street, off-road, slick) with a second table of multipliers, just as GTA 6 does with vintage and off-road tires ([`../01-gta6-reference/02-in-game-suspension.md`](../01-gta6-reference/02-in-game-suspension.md), **[GUIDE]**).

## 7.3 Water, Rain, and Hydroplaning (Aquaplaning)
**Horne's formula (NASA)** for total dynamic hydroplaning, when water film thickness exceeds the tread groove drainage capacity **[TEXTBOOK / NASA]**:
$$V_p\ [\text{mph}] = 10.35\sqrt{p\ [\text{psi}]}\quad\Longleftrightarrow\quad V_p\ [\text{km/h}] \approx 6.34\sqrt{p\ [\text{kPa}]}$$
Example: 220 kPa (31.9 psi) → **≈ 94 km/h**. The formula was derived for aircraft tires; for passenger cars it is an **order of magnitude**, and partial grip loss starts well before that speed **[TEXTBOOK, caveat]**.

**Game model [GAME MODEL]:**
1. $\mu_{molhado} = \mu_{seco}\cdot m_{agua}$ with $m_{agua} \approx 0.6$–$0.75$ (from Table 7.2).
2. Water depth $h$ (mm, from 0 = damp to 3+ = puddle) reduces critical speed: $V_p' = V_p\cdot f(h, \text{tread depth})$.
3. Above ~0.6·$V_p'$, fade $\mu$ down to ~0.1·$\mu$ at $V_p'$. Puddle on one side = yaw pull (asymmetry).
4. Puddles: detect via `RaycastParams.IgnoreWater = false` where `RaycastResult.Material == Enum.Material.Water` (Terrain water), or using tagged/attributed Parts.

## 7.4 Deformable Terrain (Mud, Sand) — Optional
- **Bekker** (terramechanics): $p = (k_c/b + k_\varphi)z^n$ relates pressure to sinkage $z$ **[TEXTBOOK: Wong ch. 2]**. Chrono implements deformable SCM terrain.
- **For games [GAME MODEL]:** each material has a maximum sinkage $z_{max}$ and sink rate; sinkage increases rolling resistance ($\propto z$), lowers effective radius, and beyond a threshold traps a 2WD vehicle while a 4x4 on knobby tires pulls out. That mirrors the Thrillbilly Mud Club mechanic in GTA 6, which Digital Foundry describes as "rich surface deformation" **[PRESS]**.
