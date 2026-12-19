> 📁 Research base — [index](../README.md) · Tires

# 3. Tire Force Models (From Simplest to Industry Standard)

> Sign convention: [`../00-methodology/units-and-conventions.md`](../00-methodology/units-and-conventions.md) (force opposes slip; $\alpha > 0 \rightarrow F_y > 0$).
> Luau implementation: [`../10-luau-architecture/04-reference-code.md`](../10-luau-architecture/04-reference-code.md) (`Tire/*` modules).

## 3.0 Quick Selection Guide
| Model | Parameters | Cost | Peak & Post-Peak Drop | Native Combined Slip | Recommended Use |
|---|---|---|---|---|---|
| Linear + clamp | 2 | minimal | no | no | prototyping |
| **Brush / Fiala** | 3–4 ($C, \mu, F_z$) | low | peak yes, drop no (optional with sliding $\mu$) | **yes (physical)** | **recommended game baseline** |
| **TMeasy** (Rill) | ~10 per load | low | **yes** | **yes** | **best cost/realism for games** |
| Magic Formula 5.2/6.1 (Pacejka) | 50–120 | medium | yes | yes (cosine weighting) | when a real `.tir` file is available |
| FTire / MF-Swift / CDTire | hundreds | high | yes | yes | industry (out of reach in Roblox) |

**Recommendation [INFERENCE]:** use TMeasy or the brush model at runtime, with parameters **tuned to match** a real MF curve (e.g., Chrono's PAC2002) at nominal load. Full MF is valuable as an offline "ground truth" for fitting the cheap runtime model.

---

## 3.1 Linear + Saturation (Prototyping Only)
$$F_y = \mathrm{clamp}(K_{y\alpha}\,\alpha,\ -\mu F_z,\ \mu F_z)$$
No peak, no transition, no combined slip. Only useful for validating the rest of the system.

## 3.2 Brush Model [TEXTBOOK: Pacejka ch. 3]
Assumptions: contact patch of length $2a$, parabolic vertical pressure distribution, elastic bristles with stiffness per unit length $c_p$ (N/m²), constant friction $\mu$.
Resulting cornering stiffness: $C = 2c_p a^2$ (N/rad).

**Pure lateral** (with $\sigma_y = \tan\alpha$, and $\theta = C/(3\mu F_z)$):
$$F_y = \begin{cases}\mu F_z\left[1 - (1 - \theta\lvert\sigma_y\rvert)^3\right]\mathrm{sgn}(\sigma_y) & \lvert\sigma_y\rvert < 1/\theta\\ \mu F_z\,\mathrm{sgn}(\sigma_y) & \text{otherwise}\end{cases}$$
Check: for small $\sigma$, $1-(1-\theta\sigma)^3 \approx 3\theta\sigma$, hence $F_y \approx 3\theta\sigma\mu F_z = C\sigma$ ✓. At $\theta\sigma = 1$: $F = \mu F_z$, continuous ✓.
Full sliding begins at $\alpha_{sl} = \arctan(3\mu F_z/C)$. With the corrected reference values ($C = 76.96$ kN/rad, $\mu = 1.0$, $F_z = 4,850$ N): $\alpha_{sl} = \arctan(0.189) = 10.7°$, very close to the MF peak (10.6°).

**Combined ("theoretical slip" version):** with $V_r = \max(\lvert\Omega\rvert R_e, v_{min})$,
$$\sigma_x = \frac{\Omega R_e - V_x}{V_r},\qquad \sigma_y = \frac{-V_y}{V_r}$$
For unequal stiffnesses ($C_x \ne C_y$), the form used in simulation **[GAME MODEL, anisotropic extension]**:
$$\vec F_{lin} = (C_x\sigma_x,\ C_y\sigma_y),\quad u = \frac{\lVert\vec F_{lin}\rVert}{3\mu F_z},\quad F = \mu F_z\left[1-(1-\min(u,1))^3\right],\quad \vec F = F\,\frac{\vec F_{lin}}{\lVert\vec F_{lin}\rVert}$$
Useful properties:
- **Locked wheel** ($\Omega = 0$): $\sigma$ grows large and the force is exactly $\mu F_z$, **opposite to the sliding velocity**. That is the physical behavior of a locked tire (the car slides straight and loses steering authority).
- Accelerating or braking automatically "steals" lateral force, because the resultant is capped at $\mu F_z$.
- **Post-peak drop:** use $\mu_{des}$ (sliding) < $\mu_{est}$ (static/peak) and interpolate by the sliding fraction: $\mu = \mu_{est} + (\mu_{des}-\mu_{est})\cdot\mathrm{smoothstep}(u)$ **[GAME MODEL]**.

## 3.3 Fiala
The brush model with a rectangular contact patch and $\mu$ varying linearly between static and sliding values with combined slip. Available in Chrono (`ChFialaTire`, JSON in `data/vehicle/hmmwv/tire/HMMWV_FialaTire.json`). In practice, it is equivalent to §3.2 with a post-peak drop.

---

## 3.4 Magic Formula (Pacejka) — General Form
$$y(x) = D\sin\!\big(C\arctan(Bx - E(Bx - \arctan Bx))\big),\qquad Y = y(x + S_H) + S_V$$
| Factor | Meaning | Effect on the Curve |
|---|---|---|
| **D** | Peak ($= \mu\cdot F_z$) | Maximum height |
| **C** | Shape factor | Limits the sine arc; $C > 1$ produces a post-peak drop |
| **B** | Stiffness factor | $BCD$ = slope at the origin = slip stiffness |
| **E** | Curvature | Shape near the peak; $E < 1$ required |
| $S_H$, $S_V$ | Shifts | Conicity, *ply-steer*, rolling resistance |

### 3.4.1 MF 5.2 — Pure Lateral Force (scaling factors $\lambda = 1$, no pressure or *turn slip*) [TEXTBOOK: Pacejka 2006/2012, ch. 4]
With $df_z = (F_z - F_{z0})/F_{z0}$ and $\gamma$ = camber (rad):
$$\begin{aligned}
S_{Hy} &= p_{Hy1} + p_{Hy2}\,df_z + p_{Hy3}\,\gamma\\
S_{Vy} &= F_z\,(p_{Vy1} + p_{Vy2}\,df_z + (p_{Vy3} + p_{Vy4}\,df_z)\gamma)\\
\alpha_y &= \alpha + S_{Hy}\\
C_y &= p_{Cy1}\\
\mu_y &= (p_{Dy1} + p_{Dy2}\,df_z)(1 - p_{Dy3}\gamma^2),\qquad D_y = \mu_y F_z\\
E_y &= (p_{Ey1} + p_{Ey2}\,df_z)\big(1 - (p_{Ey3} + p_{Ey4}\gamma)\,\mathrm{sgn}(\alpha_y)\big)\quad(\le 1)\\
K_{y\alpha} &= p_{Ky1}F_{z0}\sin\!\Big(2\arctan\frac{F_z}{p_{Ky2}F_{z0}}\Big)(1 - p_{Ky3}\lvert\gamma\rvert)\\
B_y &= K_{y\alpha}/(C_y D_y)\\
F_{y0} &= D_y\sin\!\big(C_y\arctan(B_y\alpha_y - E_y(B_y\alpha_y - \arctan B_y\alpha_y))\big) + S_{Vy}
\end{aligned}$$
Notice the $\sin(2\arctan(\cdot))$ term: cornering stiffness **rises with load, reaches a maximum** at $F_z = p_{Ky2}F_{z0}$, and then drops. That is the main physical mechanism behind load sensitivity.

### 3.4.2 MF 5.2 — Pure Longitudinal Force
$$\begin{aligned}
S_{Hx} &= p_{Hx1} + p_{Hx2}\,df_z,\qquad S_{Vx} = F_z(p_{Vx1} + p_{Vx2}\,df_z)\\
\kappa_x &= \kappa + S_{Hx},\qquad C_x = p_{Cx1}\\
\mu_x &= (p_{Dx1} + p_{Dx2}\,df_z)(1 - p_{Dx3}\gamma^2),\qquad D_x = \mu_x F_z\\
E_x &= (p_{Ex1} + p_{Ex2}\,df_z + p_{Ex3}\,df_z^2)(1 - p_{Ex4}\,\mathrm{sgn}(\kappa_x))\\
K_{x\kappa} &= F_z(p_{Kx1} + p_{Kx2}\,df_z)\,e^{p_{Kx3}df_z},\qquad B_x = K_{x\kappa}/(C_x D_x)\\
F_{x0} &= D_x\sin\!\big(C_x\arctan(B_x\kappa_x - E_x(B_x\kappa_x - \arctan B_x\kappa_x))\big) + S_{Vx}
\end{aligned}$$

### 3.4.3 Real Public Coefficients (245/40 R18 Tire, PAC2002)
Source: `projectchrono/chrono` → `data/vehicle/sedan/tire/Sedan_Pac02Tire.tir` (BSD-3 license) **[TEXTBOOK / open data]**:

| Coeff. | Value | Coeff. | Value |
|---|---|---|---|
| FNOMIN ($F_{z0}$) | 4,850 N | UNLOADED_RADIUS | 0.344 m |
| PCX1 | 1.6411 | PCY1 | 1.3507 |
| PDX1 | 1.1739 | PDY1 | 1.0489 |
| PDX2 | −0.16395 | PDY2 | −0.18033 |
| PEX1 | 0.46403 | PDY3 | −2.8821 |
| PEX2 | 0.25022 | PEY1 | −0.0074722 |
| PEX3 | 0.067842 | PEY2 | −0.0063208 |
| PEX4 | −3.7604e-5 | PEY3 | −9.9935 |
| PKX1 | 22.303 | PEY4 | −760.14 |
| PKX2 | 0.48896 | PKY1 | **−21.92** |
| PKX3 | 0.21253 | PKY2 | 2.0012 |
| PHX1 | 0.0012297 | PKY3 | −0.024778 |
| PHX2 | 0.0004318 | PHY1/2/3 | 0.0026747 / 8.9094e-5 / 0.031415 |
| PVX1 | −8.8098e-6 | PVY1/2/3/4 | 0.037318 / −0.010049 / −0.32931 / −0.69553 |
| PVX2 | 1.862e-5 | PTX1 / PTY1 / PTY2 | 2.3657 / 2.1439 / 1.9829 |
| VERTICAL_STIFFNESS | 280,835 N/m | VERTICAL_DAMPING | 2,000 N·s/m |
| **LFZO** (nominal load scaling) | **0.81** → $F_{z0}'$ = 3,928.5 N | PTX2 / PTX3 | 1.4112 / 0.56626 |

> ⚠️ **Sign pitfall:** PKY1 is **negative** because ADAMS/TNO files use a convention where positive $\alpha$ produces negative $F_y$. When porting to this base's convention, **flip the sign of $F_y$** (or use $\lvert K_{y\alpha}\rvert$) and **test with $\alpha = +5°$: it must yield $F_y > 0$**. With these coefficients (and LFZO = 0.81, $\alpha^* = \tan\alpha$), the formula gives $F_y(5°) = -4,204$ N, i.e., +4,204 N in our convention.

**Resulting curves** (recalculated in v3 with the validated port [`../validation/mf61.js`](../validation/mf61.js), LFZO = 0.81, $\alpha^* = \tan\alpha$, $\gamma = 0$, $F_z = 4,850$ N) **[CALCULATION]**:
| Input | Output |
|---|---|
| $\alpha = 5°$ | $\lvert F_y\rvert$ = 4,204 N |
| $\alpha = 10.6°$ (peak, $\alpha > 0$ side) | $\lvert F_y\rvert$ = 4,712 N ($\mu$ = 0.972) |
| $\alpha = -11.8°$ (peak, $\alpha < 0$ side) | $\lvert F_y\rvert$ = 5,052 N ($\mu$ = 1.042) — asymmetry from $S_{Vy}$ (conicity/ply-steer) |
| $\alpha = 20°$ | $\lvert F_y\rvert$ = 4,549 N (gentle drop) |
| $\kappa = 0.142$ (peak) | $F_x$ = 5,507 N ($\mu$ = 1.135) |
| $\kappa = 0.5$ | $F_x$ = 4,609 N |
| $\kappa = 1.0$ | $F_x$ = 3,966 N ($\mu$ = 0.82) |
> The previous version of this table (4,455 N at 5°, peak $\mu$ 1.012 at 10.1°, $\mu_x$ 1.174) ignored LFZO. Details in [`19-mf61-pressure-study-and-validation.md`](19-mf61-pressure-study-and-validation.md).

### 3.4.4 MF 5.2 Combined Slip (Cosine Weighting)
$$\begin{aligned}
B_{x\alpha} &= r_{Bx1}\cos(\arctan(r_{Bx2}\kappa)),\quad C_{x\alpha} = r_{Cx1},\quad E_{x\alpha} = r_{Ex1} + r_{Ex2}df_z,\quad S_{Hx\alpha} = r_{Hx1}\\
\alpha_S &= \alpha + S_{Hx\alpha}\\
G_{x\alpha} &= \frac{\cos\!\big(C_{x\alpha}\arctan(B_{x\alpha}\alpha_S - E_{x\alpha}(B_{x\alpha}\alpha_S - \arctan B_{x\alpha}\alpha_S))\big)}{\cos\!\big(C_{x\alpha}\arctan(B_{x\alpha}S_{Hx\alpha} - E_{x\alpha}(B_{x\alpha}S_{Hx\alpha} - \arctan B_{x\alpha}S_{Hx\alpha}))\big)},\qquad F_x = G_{x\alpha}F_{x0}\\[4pt]
B_{y\kappa} &= r_{By1}\cos(\arctan(r_{By2}(\alpha - r_{By3}))),\quad C_{y\kappa} = r_{Cy1},\quad E_{y\kappa} = r_{Ey1} + r_{Ey2}df_z,\quad S_{Hy\kappa} = r_{Hy1} + r_{Hy2}df_z\\
D_{Vy\kappa} &= \mu_y F_z(r_{Vy1} + r_{Vy2}df_z + r_{Vy3}\gamma)\cos(\arctan(r_{Vy4}\alpha)),\qquad S_{Vy\kappa} = D_{Vy\kappa}\sin(r_{Vy5}\arctan(r_{Vy6}\kappa))\\
\kappa_S &= \kappa + S_{Hy\kappa},\qquad G_{y\kappa} = \frac{\cos(C_{y\kappa}\arctan(\ldots\kappa_S\ldots))}{\cos(C_{y\kappa}\arctan(\ldots S_{Hy\kappa}\ldots))},\qquad F_y = G_{y\kappa}F_{y0} + S_{Vy\kappa}
\end{aligned}$$
The Chrono file does **not** supply the `R*` (combined-slip) coefficients, so Chrono falls back to defaults. Without combined-slip data, use the friction ellipse ([`04`](04-combined-slip.md)).

### 3.4.5 Self-Aligning Torque $M_z$ (Summary)
$M_z = -t\cdot F_y + M_{zr}$, where the pneumatic trail $t(\alpha)$ is largest at $\alpha = 0$ and falls toward ~0 at the limit. This is **what the driver feels through the steering wheel**: the drop in $M_z$ before the peak of $F_y$ warns of approaching breakaway. The full version (MF: $B_t, C_t, D_t, E_t$) is in Pacejka ch. 4. For games, a decreasing $t(\alpha) = t_0\cos(\ldots)$ suffices **[GAME MODEL]**. See [`../06-steering/01-geometry-and-power-steering.md`](../06-steering/01-geometry-and-power-steering.md).

---

## 3.5 TMeasy (Rill) — Best Cost/Realism for Games [TEXTBOOK: Rill, *Road Vehicle Dynamics*; DINAME 2013]
Each direction is described by **5 physically meaningful numbers**:
| Parameter | Meaning |
|---|---|
| $dF^0$ | Initial slope (slip stiffness), N |
| $s^M$, $F^M$ | Slip and force **at the peak** |
| $s^S$, $F^S$ | Slip where **full sliding** begins, and the sliding force |

Curve (for normalized slip $s \ge 0$):
$$F(s) = \begin{cases}\dfrac{dF^0\,s}{1 + \dfrac{s}{s^M}\left(\dfrac{s}{s^M} + \dfrac{dF^0 s^M}{F^M} - 2\right)} & 0 \le s \le s^M\\[10pt]
F^M - (F^M - F^S)\,\sigma^2(3 - 2\sigma),\quad \sigma = \dfrac{s - s^M}{s^S - s^M} & s^M < s \le s^S\\[6pt]
F^S & s > s^S\end{cases}$$
Checks: $F(0) = 0$, $F'(0) = dF^0$, and $F(s^M) = F^M$ (substituting: $dF^0 s^M/(dF^0 s^M/F^M) = F^M$) ✓. The segment between $s^M$ and $s^S$ is a Hermite polynomial (smooth transition) ✓.

**Slip in TMeasy** (singularity-free): $s_x = \dfrac{-(V_x - R_e\Omega)}{R_e\lvert\Omega\rvert + v_N}$, $s_y = \dfrac{-V_y}{R_e\lvert\Omega\rvert + v_N}$, where $v_N$ is a small fictitious velocity.

**Combined slip (generalized slip):**
$$\hat s_x = \frac{s_x^M}{s_x^M + s_y^M} + \frac{F_x^M/dF_x^0}{F_x^M/dF_x^0 + F_y^M/dF_y^0},\qquad \hat s_y = \frac{s_y^M}{s_x^M + s_y^M} + \frac{F_y^M/dF_y^0}{F_x^M/dF_x^0 + F_y^M/dF_y^0}$$
$$s = \sqrt{(s_x/\hat s_x)^2 + (s_y/\hat s_y)^2},\qquad \cos\varphi = \frac{s_x/\hat s_x}{s},\quad \sin\varphi = \frac{s_y/\hat s_y}{s}$$
Combined parameters are interpolated by direction:
$dF^0 = \sqrt{(dF_x^0\hat s_x\cos\varphi)^2 + (dF_y^0\hat s_y\sin\varphi)^2}$, $s^M = \sqrt{(\tfrac{s_x^M}{\hat s_x}\cos\varphi)^2 + (\tfrac{s_y^M}{\hat s_y}\sin\varphi)^2}$, $F^M = \sqrt{(F_x^M\cos\varphi)^2 + (F_y^M\sin\varphi)^2}$; same for $s^S$, $F^S$.
Result: $F = F(s)$; $F_x = F\cos\varphi$, $F_y = F\sin\varphi$.

**Load dependence** (data at $F_{zN}$ and $2F_{zN}$; quadratic interpolation):
$$X(F_z) = \frac{F_z}{F_{zN}}\left[2X_1 - \tfrac12 X_2 - \left(X_1 - \tfrac12 X_2\right)\frac{F_z}{F_{zN}}\right]$$
with $X_1 = X(F_{zN})$ and $X_2 = X(2F_{zN})$. Check: at $F_z = F_{zN}$ it gives $2X_1 - \tfrac12X_2 - X_1 + \tfrac12X_2 = X_1$ ✓; at $2F_{zN}$ it gives $2(2X_1 - \tfrac12X_2) - 4(X_1 - \tfrac12X_2) = X_2$ ✓. Apply this interpolation to the force quantities ($dF^0$, $F^M$, $F^S$). The slip thresholds ($s^M$, $s^S$) are typically interpolated linearly.

### 3.5.1 Baseline TMeasy Parameters Fitted to the Reference Tire (PAC2002) at $F_{zN} = 4,850$ N
Derived in this research from the curves in Table 3.4.3 **[INFERENCE — fit to characteristic points]**:
| Direction | $dF^0$ | $s^M$ | $F^M$ | $s^S$ | $F^S$ |
|---|---|---|---|---|---|
| Longitudinal ($\kappa$) | 114 kN | 0.142 | 5.51 kN | 1.0 | 3.97 kN |
| Lateral ($\tan\alpha$) | 77 kN | 0.187 (≈10.6°) | 4.71 kN ($\alpha>0$ side; 5.05 kN opposite side; use ~4.88 kN = $D_y$ for a symmetric model) | 0.364 (≈20°) | 4.55 kN |
At $2F_{zN}$ (9,700 N): peak forces become **1.57× (lateral, 7,386 N)** and **1.64× (longitudinal, 9,051 N)**; $\mu$ drops to 0.784 and 0.933; $dF^0$ becomes **1.09× (lateral, 84.2 kN/rad)** and **2.67× (longitudinal, 305 kN)** due to the exponential PKX3 term **[CALCULATION]**.

---

## 3.6 Choosing Parameters by Vehicle "Personality" [GAME MODEL]
| Archetype | Peak $\mu$ | Sliding/Peak $\mu$ | Lateral Peak | Relative Stiffness | Feel |
|---|---|---|---|---|---|
| Street sedan / van (touring tire) | 0.9–1.0 | 0.85–0.9 | 7–10° | 1.0× | Predictable, mild understeer |
| Sports car (UHP tire) | 1.05–1.15 | 0.85 | 6–9° | 1.2–1.4× | Crisp response |
| Vintage muscle (bias-ply / classic tire) | 0.75–0.85 | 0.8 | 10–14° | 0.6–0.8× | Breaks away early, "dances" |
| Off-road (M/T tire) on asphalt | 0.75–0.85 | 0.9 | 10–15° | 0.7× | Vague, but progressive |
| Track slick | 1.3–1.6 | 0.75 | 5–7° | 1.5× | Strong peak, abrupt drop-off |

> **[INFERENCE]** ranges consistent with the reference MF dataset and qualitative literature. These are not measurements. Use the protocol in [`../01-gta6-reference/04-measurement-protocol.md`](../01-gta6-reference/04-measurement-protocol.md) to calibrate against GTA 6 feel.
