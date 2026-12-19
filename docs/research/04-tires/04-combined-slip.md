> 📁 Research base — [index](../README.md) · Tires

# 4. Combined Slip (Braking/Accelerating + Cornering Simultaneously)

## 4.1 The Phenomenon
A tire has **one** friction "budget." If part of it is spent accelerating or braking, less remains for cornering—and vice versa. This produces:
- **Power oversteer** (spinning rear tires lose lateral force) → drifting and power-oversteer.
- **Understeer under heavy braking into a turn** (saturated front tires).
- **Handbrake turns** (locked rear axle: large $\sigma$ → force purely opposite the slide → the rear steps out).
- **Trail braking** (light braking on turn-in transfers load forward, improving turn-in rotation).

## 4.2 Friction Circle / Ellipse (Kamm)
$$\left(\frac{F_x}{F_{x,max}}\right)^2 + \left(\frac{F_y}{F_{y,max}}\right)^2 \le 1$$
- A circle if $F_{x,max} = F_{y,max}$; an ellipse when $\mu_x \ne \mu_y$. On the reference tire, $\mu_x/\mu_y = 1.135/1.007$ (v3-corrected values), i.e., an ellipse elongated longitudinally **[CALCULATION, [`03`](03-force-models.md)]**.
- **Classic pitfall:** clamping $F_x$ and $F_y$ **independently** (per-axis clamp) allows a resultant force up to $\sqrt{2}\,\mu F_z$—**41% higher** than reality. This is a common bug in raycast car systems.

## 4.3 Three Ways to Implement It (Worst to Best)
| Method | How | Problem |
|---|---|---|
| **A. Ellipse scaling** | Compute independent $F_{x0}(\kappa)$ and $F_{y0}(\alpha)$; if the normalized sum exceeds 1, scale the vector down | The **direction** of the resultant force is wrong (it should oppose the sliding velocity), and there is no interaction below the limit |
| **B. MF weighting functions** ($G_{x\alpha}$, $G_{y\kappa}$) | See [`03`](03-force-models.md) §3.4.4 | Requires measured `R*` coefficients; without them, the weights are guesswork |
| **C. Physical combined slip** (brush / TMeasy) | A single slip vector → a single curve → force opposes slip | No meaningful downside for games. **Recommended** |

## 4.4 Why Method C Gets the Direction Right
The contact patch sliding velocity is $\vec V_s = (V_x - \Omega R_e,\ V_y)$. In the brush model with common denominator $V_r$:
$$(\sigma_x, \sigma_y) = \frac{-\vec V_s}{V_r}$$
Therefore, with equal stiffnesses, the force is **antiparallel to $\vec V_s$**, matching Coulomb friction when fully sliding. With unequal stiffnesses, direction in the adhesion zone follows elastic deformation (correct) and converges to $-\vec V_s$ in full sliding if you apply the rule below:

**Full-sliding direction rule [GAME MODEL, recommended]:** when $u \ge 1$ (full sliding), use the direction of $-\vec V_s$ instead of the linear force direction. Across the transition, blend the two directions with the same `smoothstep(u)`.

## 4.5 Reference Numbers (245/40 R18 Tire, $F_z = 4,850$ N, Brush Model, $\mu = 1.0$)
With $C_x = 114.3$ kN and $C_y = 76.96$ kN/rad (v3-corrected values, see [`03`](03-force-models.md)); $3\mu F_z = 14,550$ N:
| $\kappa$ | $\alpha$ | $F_{lin}$ (N) | $u$ | Total Force (N) | Lateral (N) | Longitudinal (N) | Commentary |
|---|---|---|---|---|---|---|---|
| 0 | 3° | 4,033 | 0.28 | 3,019 | 3,019 | 0 | Normal cornering |
| 0.03 | 3° | 5,294 | 0.36 | 3,601 | 2,744 | 2,332 | Light throttle: total rises, lateral drops 9% |
| 0.10 | 3° | 12,119 | 0.83 | 4,827 | 1,607 | 4,552 | Hard acceleration: lateral −47% |
| 0.20 | 3° | 23,210 | 1.60 | 4,850 | 843 | 4,776 | Wheelspin: lateral −72% → rear steps out |
(Computed by script using the formulas in [`03`](03-force-models.md) §3.2, approximating $\sigma_x \approx \kappa$ and $\sigma_y \approx \tan\alpha$ in this range; components are $F\cdot F_{i,lin}/F_{lin}$ **[CALCULATION]**.)

**Design takeaway:** this table is what naturally gives players the **power oversteer** of a Ganado (RWD, see [`../01-gta6-reference/01-official-facts.md`](../01-gta6-reference/01-official-facts.md)) with zero "tricks"—purely from tire physics.

## 4.6 Interaction with Load Transfer
The force curve depends on $F_z$, which changes every step (acceleration, braking, cornering). The outside tire gains load, yet its $\mu$ drops ([`05`](05-load-pressure-camber-temperature.md)). **Always** evaluate the tire model with the current step's $F_z$ from the suspension—never with a static load.
