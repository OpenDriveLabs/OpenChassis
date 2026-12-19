> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Suspension — Fundamentals and Formulas Common to All Types

### 4.1 Quarter-Car Model (2 DOF): Foundation of Any Simulation
$$m_s\ddot z_s = -k_w(z_s - z_u) - c(\dot z_s - \dot z_u)$$
$$m_u\ddot z_u = k_w(z_s - z_u) + c(\dot z_s - \dot z_u) - k_t(z_u - z_r)$$
- $m_s$ = corner sprung mass, $m_u$ = unsprung mass (wheel + hub + brake + portion of arms), $k_t$ = tire vertical stiffness, $z_r$ = road profile.
- **Two natural frequencies:** body $f_s \approx \frac{1}{2\pi}\sqrt{\frac{k_{ride}}{m_s}}$ (with $k_{ride} = \frac{k_w k_t}{k_w + k_t}$, spring and tire in series) and *wheel hop* $f_u \approx \frac{1}{2\pi}\sqrt{\frac{k_w + k_t}{m_u}}$.
- Verified example: $k_w = 33.3$ kN/m, $k_t = 250$ kN/m, $m_u = 40$ kg → $f_u = \frac{1}{2\pi}\sqrt{283,300/40} \approx 13.4$ Hz. **Roblox consequence:** a ~13 Hz *wheel hop* requires an integration step much smaller than 1/13 s. At 60 Hz without sub-stepping it is poorly resolved; at 240 Hz it works cleanly.

### 4.2 Spring Rate vs. Wheel Rate (*Motion Ratio*) — the Most Common Mistake
$$k_{\text{wheel}} = k_{\text{spring}}\cdot MR^2,\qquad MR = \frac{\Delta x_{\text{spring}}}{\Delta x_{\text{wheel}}}$$
In a raycast suspension you simulate the **wheel rate**. If you plug in real catalog spring rates (N/mm), multiply by $MR^2$. MacPherson struts have $MR \approx 0.9$–$1.0$; double wishbones with the spring mounted on the lower arm have $MR \approx 0.5$–$0.7$ **[TEXTBOOK, order of magnitude]**.

**Correction to Section 3.1 of the original draft:** the formula $k = m(2\pi f)^2$ must use the corner **sprung mass** (excluding unsprung mass) and yields the **wheel rate**, not the spring rate.

### 4.3 Natural Frequency and Damping (Sourced Reference Values)
| Application | Ride frequency | Source |
|---|---|---|
| Passenger cars | **0.5 – 1.5 Hz** | OptimumG, *Springs & Dampers Tech Tip 1*: https://optimumg.com/wp-content/uploads/2020/01/SpringsDampers_Tech_Tip_1.pdf |
| Race sedans / moderate-downforce formula cars | **1.5 – 2.0 Hz** | same |
| High-downforce cars | **3.0 – 5.0+ Hz** | same (via skill-lync, citing the tech tip) |

| Damping ratio (ζ) | Value | Source |
|---|---|---|
| Street (comfort → response) | **0.3 – 0.5** | OptimumG: https://optimumg.com/spring-brake |
| Race cars | **0.6 – 1.0** | same |
| Roll gradient, low-downforce sedans | **1.0 – 1.8 °/g** | OptimumG Tech Tip 2 |
| Roll gradient, high-downforce cars | **0.2 – 0.7 °/g** | same |

> The original draft puts "modern street cars" at 1.4–1.8 Hz and "supercars" at 2.0–3.0 Hz. That sits **above** OptimumG's reference for passenger vehicles. Adjustment: ordinary passenger car 1.0–1.4 Hz, street sports car 1.4–1.8 Hz, non-aero track car 1.8–2.2 Hz **[INFERENCE calibrated to OptimumG]**.

### 4.4 Roll Stiffness, Load Transfer, and Roll Center
Using the anti-roll bar convention from the code ($\Delta F = k_{arb}(x_L - x_R)$):
$$K_\phi = t^2\left(\frac{k_w}{2} + k_{arb}\right)\quad[\text{N·m/rad, per axle}]$$
Roll gradient:
$$\frac{\phi}{a_y}\Big[\tfrac{\text{rad}}{g}\Big] = \frac{m_s\, g\, h'}{K_{\phi f} + K_{\phi r} - m_s\, g\, h'}$$
where $h'$ = vertical distance from the CG to the roll axis. Front lateral load transfer (simplified, neglecting unsprung mass):
$$\Delta F_{z,f} = \frac{m\,a_y}{t_f}\left[h'\frac{K_{\phi f}}{K_{\phi f}+K_{\phi r}} + \frac{l_r}{L}h_{rc,f}\right]$$
The first term is the **elastic** component (goes through the springs and produces roll); the second is the **geometric** component (goes through the control arms and produces no roll). This is how RAGE's `fRollCentreHeight` reduces body roll.

### 4.5 Geometry: Camber Gain, Anti-Dive, Anti-Squat
- **Camber gain per unit travel** ≈ $1/l_{FVSA}$ (rad per meter of travel), where $l_{FVSA}$ is the front-view swing arm length. A short virtual arm yields aggressive camber gain; an infinite arm (parallel links) yields zero. This **replaces** the unsourced coefficients in the original draft ($-1.8x + 14x^2$, $-6.5x$).
- **Front anti-dive (%)** = $\tan\theta_f\cdot\frac{L}{h_{cg}}\cdot(\text{front brake \%})\cdot 100$, where $\theta_f$ is the side-view angle of the line from contact patch to instant center.
- **Rear anti-squat (driven solid axle)** = $\tan\theta_r\cdot\frac{L}{h_{cg}}\cdot 100$. Above 100%, the rear **rises** on launch, like drag-race muscle cars.
- In a raycast suspension, anti-dive/anti-squat are implemented either by applying the tire's longitudinal force at a higher point or by adding a vertical force $F_x\tan\theta$ at that corner.
