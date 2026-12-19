> 📁 Research knowledge base — [index](../README.md) · Tires

# 13. Self-aligning torque ($M_z$), pneumatic trail, and steering feedback

## 13.1 Why $M_z$ warns of the limit BEFORE $F_y$ drops [TEXTBOOK: Pacejka ch. 3–4; Milliken ch. 2]
When a tire rolls at a small slip angle $\alpha$:
- Across the **leading** half of the contact patch (length $2a$), the tread elements adhere and their deflection grows almost linearly from front to back.
- Therefore, the resultant lateral force $F_y$ **does not act at the hub center**, but behind it by a distance called the **pneumatic trail** ($t_p > 0$).
- This produces a moment about the wheel's vertical axis that **tends to align the wheel with the velocity vector**:
$$M_z = -t_p(\alpha)\,F_y(\alpha) + M_{zr}(\alpha)$$
(For $M_z$ in our right-handed convention with $+z$ upward: $\alpha > 0$ produces $F_y > 0$ to the left and $M_z < 0$, turning the wheel to the right back toward $\alpha = 0$.)

**The key phenomenon:** as $\alpha$ grows and the rear of the contact patch begins to slide (`01` §1.3), the center of pressure migrates **forward** toward the wheel center ($t_p \to 0$, and can even turn slightly negative due to normal-pressure asymmetry!). As a result, **$\lvert M_z\rvert$ peaks around ~3–5° and drops sharply well before the $F_y$ peak (~10°)**. In real life, the steering wheel "goes light" in the driver's hands moments before the front end washes out.

## 13.2 Analytical brush model vs. Magic Formula [TEXTBOOK: Pacejka ch. 3 and ch. 4]
In the parabolic brush model (`03` §3.2), with $w = 1 - \min(u, 1)$ where $u = \theta\lvert\tan\alpha\rvert$ ($u = 1$ is full sliding):
$$t_p(u) = \frac{1}{3}a\,\frac{w^3(4 - w)}{1 - w^3 + \varepsilon}\quad(0 \le u < 1),\qquad t_p(0) = \frac{1}{3}a,\qquad t_p(u \ge 1) = 0$$
- For a 245/40 R18 tire at 4,850 N, $2a \approx 0.14\text{ m}$ ($a \approx 0.070\text{ m}$) → $t_p(0) \approx 23\text{–}40\text{ mm}$ (in real radial tires it is ~0.25–0.30 of the total length $2a$ due to lateral bending of the steel belt **[TEXTBOOK]**).

In **Magic Formula 6.1** (implemented in `validation/mf61.js`, eq. 4.E31–4.E47 and 4.E71–4.E78):
$$t(\alpha_t) = D_t\cos\!\Big(C_t\arctan\big(B_t\alpha_t - E_t(B_t\alpha_t - \arctan B_t\alpha_t)\big)\Big)\cos\alpha'$$
$$M_z = -t(\alpha_{t,eq})\,F_{y,\gamma=0} + M_{zr}(\alpha_{r,eq}) + s\cdot F_x$$
where **under combined slip** a crucial third term **$s\cdot F_x$** appears: lateral deflection offsets the line of action of the longitudinal force $F_x$ by a lateral moment arm $s$ (cm), producing *torque steer* on FWD cars accelerating hard out of a corner!

## 13.3 Illustrative calculated curve ($F_z = 4,850\text{ N}$, symmetric PAC2002 v3 $F_y$ + Pacejka trail $t_0 = 38\text{ mm}$) [CALCULATION]
*(Note: Chrono's `Sedan_Pac02Tire.tir` includes the longitudinal/lateral/relaxation blocks; pairing a standard passenger-car trail curve with $D_t = 0.038\text{ m}, B_t = 10.5, C_t = 1.25, E_t = -0.5$ to the v3 $F_y$ yields the classic behavior):*
| $\alpha$ (°) | $F_y$ (N) | Trail $t_p$ (mm) | $M_z = -t_p F_y$ (N·m) | Physical interpretation |
|---|---|---|---|---|
| 1.0° | 1,309 | 37.0 | −48.5 | Firm steering wheel building weight |
| **4.0°** | 3,901 | 25.5 | **−99.6 ($M_z$ peak!)** | Maximum steering weight (still at 80% of lateral grip) |
| 8.0° | 4,799 | 9.8 | −47.1 | **Steering lightens by −53%**, warning that the limit has arrived |
| **10.6°** | **4,882 ($F_y$ peak)** | 3.8 | −18.4 | Maximum cornering limit; $M_z$ nearly zero |
| 14.0° | 4,857 | −1.0 | +4.9 | Full understeer; trail slightly inverted |

## 13.4 Total kingpin moment and static steering (*scrub / bore torque*) [TEXTBOOK]
1. **In motion:** the moment pulling the steering back toward center sums the **mechanical trail** $t_m$ from caster (`06-steering/01-geometry-and-power-steering.md` §1.4) with the pneumatic trail:
$$M_{\text{steer}} = -\big(t_m + t_p(\alpha)\big)\,F_y + r_{\text{scrub}}\,F_{x,\text{L-R}}$$
   Because $t_m$ (~15–30 mm) does **not** vanish during sliding, the wheel gets lighter as $t_p \to 0$ yet still preserves a self-aligning tendency when counter-steering a drift!
2. **Stationary vehicle (*parking / bore torque*, Pacejka ch. 4 *turn slip*):** turning the steering wheel at $V_x = 0$ twists the contact patch against the asphalt. Approximate maximum static torque for a circular disk of equivalent radius $R_p \approx \sqrt{A_{\text{patch}}/\pi}$ (~75 mm):
$$M_{z,\text{static,max}} \approx \frac{2}{3}\,\mu\,F_z\,R_p\ \ [\text{N·m}]$$
   Example: $\mu = 1.0, F_z = 4,088\text{ N}, R_p = 0.075\text{ m}$ → **≈ 204 N·m per wheel** (~400 N·m across the axle!). That is why cars without hydraulic or electric power steering are extremely heavy to maneuver at a standstill.

## 13.5 How to use it in Roblox (even without a G29 wheel) [GAME MODEL]
Roblox has no native USB wheel *force feedback* API, but $M_z$ drives **three visible mechanics**:
- **Steering self-return rate when the player releases the stick/key:** scale the return rate proportionally to $(t_m + t_p)\lvert F_y\rvert$ — on ice ($\mu = 0.1$) the steering returns slowly; on dry asphalt at 80 km/h it snaps back quickly and self-aligns during a drift.
- **Asymmetric brake/puncture pull (*scrub radius* $r_{\text{scrub}} \approx 10\text{–}30\text{ mm}$):** puncturing a front tire or braking with one wheel on grass creates $\Delta F_x \cdot r_{\text{scrub}}$, gently pulling the steering angle unless the player corrects it.
- **Gamepad haptic feedback (`HapticService` outside `BindToSimulation`):** the sharp drop in $\lvert M_z\rvert$ when $u > 0.8$ is the ideal trigger for subtle understeer vibration in the controller triggers/motors.
