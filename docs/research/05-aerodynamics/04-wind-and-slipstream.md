> 📁 Research base — [index](../README.md) · Aerodynamics

# 4. Wind, Crosswinds, Slipstream, and Wake

## 4.1 Air-relative velocity
$$\vec V_{rel} = \vec V_{car} - \vec V_{wind}$$
**All** formulas in [01-how-it-works.md](01-how-it-works.md) use $\vec V_{rel}$. Headwinds increase drag; tailwinds reduce it.

## 4.2 Crosswinds
Aerodynamic yaw angle: $\beta = \arctan(V_{rel,lateral}/V_{rel,long})$.
- $C_S(\beta) \approx C_{S\beta}\,\beta$ for small $\beta$; $C_{S\beta}$ ≈ 2–4 /rad for passenger cars **[TEXTBOOK: Hucho, range]**.
- The **lateral center of pressure** typically sits **ahead of** the CG on road cars. Because of this, a crosswind yaws the car **away from the wind** (turns the nose downwind), and the driver steers to correct it.
- **Gusts** (tunnel exits, bridges, passing trucks) are what players actually feel. Model them with smooth temporal noise on local wind **[GAME MODEL]**.

## 4.3 Drafting / slipstream (following another vehicle)
**Real-world data (NREL, truck platooning):** the trailing truck saved up to **9.7%** fuel and the lead truck up to **5.3%**, with drag reductions **over 16%** **[OFFICIAL: NREL]**.
- The **lead** vehicle also benefits: the trailing vehicle "fills" the low-pressure wake behind it.
- At typical gameplay following distances (5–20 m), drag reduction on the trailing car is substantial and falls off with both longitudinal distance and lateral offset.

**Game model [GAME MODEL]:**
$$C_{D,eff} = C_D\,\big(1 - k_{max}\,f_d(d)\,f_y(y)\big),\qquad f_d = e^{-d/d_0},\quad f_y = e^{-(y/w)^2}$$
- $d$: distance behind the lead vehicle; $y$: lateral offset; $w$ ≈ lead vehicle width; $d_0$ ≈ 3–6 car lengths; $k_{max}$ ≈ 0.3–0.4.
- The lead vehicle receives a small reduction (≈ 0.05–0.1) if $d$ < 1 car length.
- **Also reduces downforce** on the trailing car (dirty air): multiply negative $C_L$ by ~(1 − 0.5·$f_d f_y$). This makes cornering overtakes harder, just like in real motorsport **[INFERENCE]**.
- Implementation: perform the spatial query for nearby vehicles **outside** the simulation step (list updated roughly every 0.1 s), and pass it in as an input to the physics core.

## 4.4 Roblox's `GlobalWind`
`Workspace.GlobalWind` (Vector3, stud/s) affects grass, clouds, and particles, and has *simulation access* **[ROBLOX-DOC]**. Using it as $\vec V_{wind}$ in the core keeps visuals (swaying grass) consistent with vehicle physics. Convert to m/s (÷3.57).
