> 📁 Research base — [index](../README.md) · Mass and weight

# 2. Load Transfer (the "Weight" the Player Feels)

> Diving under braking, squatting on throttle, and leaning in corners: load transfer is what gives GTA its heavy-car feel. Suspension does **not** change total steady-state load transfer — only **how** it is split between axles and **how quickly** it builds up.

## 2.1 Longitudinal (Acceleration / Braking) [TEXTBOOK: Gillespie]
$$\Delta F_{z,long} = \frac{m\,a_x\,h}{L}\qquad(\text{leaves rear axle and moves to front under braking})$$
Reference car: 0.8 g braking → **2,398 N** (29% of static front weight). At 1.0 g → 2,998 N.
- Consequence: under hard braking, the front carries 10,573 N and the rear carries 4,142 N. **The rear gets light**, and trail-braking without ABS causes the rear to step out.
- **Anti-dive / anti-squat** (suspension geometry) reduce the *body pitch motion*, not the total load transfer. Details in `03-suspension/01-fundamentals-and-formulas.md`.

## 2.2 Total Lateral Load Transfer
$$\Delta F_{z,lat,total} = \frac{m\,a_y\,h}{t}$$
Example at 0.9 g: **4,699 N**, summed across both axles (assuming equal tracks).

## 2.3 Front/Rear Split (What Sets Understeer / Oversteer) [TEXTBOOK: Milliken ch. 18; Gillespie ch. 6]
For each axle $i$ (f/r), lateral load transfer has **3 components**:
$$\Delta F_{z,i} = \frac{1}{t_i}\Big[\underbrace{m_s a_y \frac{l_{\text{opposite}}}{L} z_{RC,i}}_{\text{geometric (roll center)}} + \underbrace{m_{u,i} a_y r_i}_{\text{unsprung}} + \underbrace{K_{\phi,i}\,\phi}_{\text{elastic (springs + bar)}}\Big]$$
with roll angle
$$\phi = \frac{m_s a_y h_{rm}}{K_{\phi f} + K_{\phi r} - m_s g h_{rm}}$$
- $z_{RC,i}$: roll center height at axle $i$; $h_{rm}$: vertical distance from sprung CG to the roll axis; $K_\phi$ (N·m/rad): roll stiffness of each axle; $r_i$: wheel center height.
- **Golden rule:** the axle with the **larger share** of $K_\phi$ receives more elastic load transfer → due to tire load sensitivity (`04-tires/05-load-pressure-camber-temperature.md` §5.1), **that axle loses relative grip**.
  - More roll stiffness up front (stiffer front anti-roll bar) → **understeer**.
  - More roll stiffness in the rear → **oversteer**.
- **Roll gradient** of the reference car ($m_s$ = 1,340 kg, $h_{rm}$ = 0.42 m, $K_{\phi f}$ = 50 kN·m/rad, $K_{\phi r}$ = 35 kN·m/rad): **4.0°/g**, or 3.6° at 0.9 g. Real-world range: sedan 4–7°/g, sports car 1.5–3°/g **[TEXTBOOK: Milliken, ranges]**.
- GTA V (RAGE) exposes this exact control via `fAntiRollBarForce`, `fAntiRollBarBiasFront`, and `fRollCentreHeightFront/Rear` **[RAGE-DATA]**: see `01-gta6-reference/03-rage-handling-meta.md`.

## 2.4 Dynamics: How Load **Arrives** (Visual and Tactile "Weight")
Steady-state formulas cover equilibrium, but what the player feels is the **transient**: the body (sprung mass) is a roll/pitch oscillator.
- Roll: $I_{xx}\ddot\phi + c_\phi\dot\phi + (K_\phi - m_s g h_{rm})\phi = m_s a_y h_{rm}$.
- **In a per-corner raycast suspension model, this emerges automatically**: each spring/damper pushes on the Roblox rigid chassis, and the solver integrates roll and pitch. You do **not** add $\Delta F_z$ manually; each tire's load = spring + damper (+ anti-roll bar) force at that corner.
- **Typical GTA "slow" weight feel** [INFERENCE from video analysis, see `01-gta6-reference/02-in-game-suspension.md`]: low roll damping (ζ ≈ 0.2–0.35) and ride frequency 1.0–1.4 Hz. The body "rocks" and settles in ~0.5–1 s. Race cars: ζ ≈ 0.6–0.7 and 2–3 Hz.

## 2.5 Common Mistakes
| Mistake | Symptom | Fix |
|---|---|---|
| Using static load in the tire model | Car never feels "heavy", never understeers/rotates under braking | $F_z$ comes from the spring every step |
| CG at ground level (bottom of chassis) | Zero body roll; drives like a go-kart | Real CG at 0.45–0.7 m (via `Massless` + ballast) |
| CG too high (decorative parts have mass) | Flips in every corner | `Massless = true` on visual meshes |
| Applying tire force at the CG | Zero roll from lateral force | Apply **at the contact patch** (or wheel center + moment) |
| Applying force at the contact patch **with** overly stiff suspension | Flips over | Apply at the **roll center** (common game trick) or tune $K_\phi$ **[GAME-MODEL]** |
