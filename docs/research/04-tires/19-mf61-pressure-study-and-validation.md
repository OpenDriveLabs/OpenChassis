> 📁 Research knowledge base — [index](../README.md) · Tires

# 19. MF 6.1 inflation-pressure study and cross-validation (`mf61.js`)

> This file documents: (1) the physical-mathematical **Magic Formula 6.1** inflation-pressure model, (2) the audit that fixed the `LFZO = 0.81` scaling error and $\alpha^* = \tan\alpha$ in the reference values from v2 to v3, and (3) numerical validation of [mf61.js](../validation/mf61.js) against 1,980 independent points.

---

## 19.1 Inflation pressure in Magic Formula 6.1 [TEXTBOOK: Besselink, Schmeitz & Pacejka, *Vehicle System Dynamics* 48 (Suppl. 1), 2010, DOI `10.1080/00423111003748088`]

Up through MF 5.2 (`FITTYP = 6` / `21`), coefficients applied only at a single fixed pressure. **MF 6.1 (`FITTYP = 61`)** introduced the dimensionless pressure deviation $dp_i$ around nominal pressure `NOMPRES` ($p_0$):
$$dp_i = \frac{p - p_0}{p_0}$$
where $p$ and $p_0$ are gauge pressures in the same unit (Pa or kPa; e.g., $p_0 = 220\text{ kPa}$, $p = 160\text{ kPa} \Rightarrow dp_i = -0.273$).

### Exact pressure equations implemented in `validation/mf61.js`
| Physical property | MF 6.1 coefficients | Pressure multiplier / modification ($dp_i$) | Dominant physical effect |
|---|---|---|---|
| **Vertical stiffness** $C_z$ | `PFZ1` ($\approx 0.65\text{–}0.85$) | $C_z(p) = C_{z0}\,(1 + p_{Fz1}\,dp_i)$ | Air supports ~80% of the load (`01` §1.1): raising pressure stiffens the tire almost linearly |
| **Longitudinal stiffness** $K_{x\kappa}$ | `PPX1`, `PPX2` | $\times (1 + p_{Px1}\,dp_i + p_{Px2}\,dp_i^2)$ | Contact patch shortens at high pressure ($p_{Px1}$ is usually negative on passenger tires), lowering $K_{x\kappa}$ at light/medium load |
| **Longitudinal friction** $\mu_x$ | `PPX3`, `PPX4` | $\times (1 + p_{Px3}\,dp_i + p_{Px4}\,dp_i^2)$ | $p_{Px3} < 0$ and $p_{Px4} < 0$: over-inflation concentrates pressure in the tread center and lowers peak $\mu_x$ |
| **Cornering stiffness** $K_{y\alpha}$ | `PPY1`, `PPY2` | $p_{Ky1}F_{z0}'\mathbf{(1 + p_{Py1}dp_i)}\sin\!\left(p_{Ky4}\arctan\dfrac{F_z/F_{z0}'}{p_{Ky2}\mathbf{(1 + p_{Py2}dp_i)}}\right)$ | **Competition between two effects:** `PPY1` scales carcass stiffness / length $2a$, while `PPY2` shifts the load-saturation peak! At light load, high pressure shortens the patch and reduces $K_{y\alpha}$; at heavy load, higher pressure prevents sidewall collapse and **increases** $K_{y\alpha}$ |
| **Lateral friction** $\mu_y$ | `PPY3`, `PPY4` | $\times (1 + p_{Py3}\,dp_i + p_{Py4}\,dp_i^2)$ | Quadratic term $p_{Py4} < 0$ captures the **optimal pressure** (under-inflated loads the edges and unloads the center; over-inflated loses contact area) |
| **Camber stiffness** $K_{y\gamma 0}$ | `PPY5` | $\times (1 + p_{Py5}\,dp_i)$ | Fine-tuning of camber thrust with pressure |
| **Pneumatic trail** $D_t$ | `PPZ1` ($> 0$), `PPZ2` | $D_t \propto (1 - p_{Pz1}\,dp_i)$ | Higher pressure produces a shorter patch ($2a \downarrow$) → **smaller pneumatic trail** (lighter, quicker steering!) |

### Calculated numerical example ($p_0 = 220\text{ kPa}$, $F_z = 4,850\text{ N}$, PAC2002 v3 baseline + published passenger-car MF 6.1 coefficients: `PFZ1 = 0.70`, `PPX1 = -0.35`, `PPX2 = 0.38`, `PPX3 = -0.09`, `PPX4 = -0.06`, `PPY1 = -0.62`, `PPY2 = -0.06`, `PPY3 = -0.08`, `PPY4 = -0.10`) [CALCULATION]
| Pressure $p$ | $dp_i$ | $C_z$ (kN/m) | $K_{x\kappa}$ (kN) | $\mu_x$ | $\lvert K_{y\alpha}\rvert$ (kN/rad) | $\mu_y$ | Steering feel |
|---|---|---|---|---|---|---|---|
| **160 kPa (23.2 psi — low)** | −0.273 | 227.2 (−19%) | 128.4 | 1.158 | 89.3 | 1.021 | Vertically soft; heats heavily ($C_{rr}\uparrow$) and risks hitting the rim over potholes |
| **190 kPa (27.6 psi)** | −0.136 | 254.0 (−10%) | 120.5 | 1.148 | 83.2 | 1.016 | More mechanical grip at low speed, comfortable vertical response |
| **220 kPa (31.9 psi — nominal)** | 0.000 | **280.8** | **114.3** | **1.135** | **77.0** | **1.007** | Nominal baseline balance |
| **250 kPa (36.3 psi)** | +0.136 | 307.6 (+10%) | 109.6 | 1.120 | 70.7 | 0.994 | Sharper bounce over bumps, lower $C_{rr}$, rear breaks away more easily |
| **280 kPa (40.6 psi — high)** | +0.273 | 334.4 (+19%) | 106.6 | 1.103 | 64.4 | 0.977 | Stiffer, loses ~3% $\mu$ and has shorter trail (a real amateur drifting trick!) |

> **Bringing pressure into Luau runtime at zero cost [GAME MODEL]:** store `dpi = (pressure - nominalPressure) / nominalPressure` per wheel and scale only `Cz *= (1 + 0.7 * dpi)`, `muPeak *= (1 - 0.08 * dpi - 0.10 * dpi * dpi)`, and `rollingResistance *= (1 - 0.35 * dpi)`. That immediately links gas heating (`05` §5.4), off-road *airing down* (`16` §16.3), and slow puncture leaks!

---

## 19.2 Audit v2 → v3: the `LFZO = 0.81` error in `Sedan_Pac02Tire.tir` [CALCULATION / AUDIT]

In round 2, the tables in `04-tires/` evaluated the coefficients from `projectchrono/chrono` (`data/vehicle/sedan/tire/Sedan_Pac02Tire.tir`) implicitly assuming `LFZO = 1.0` and passing $\alpha$ directly in radians. Inspecting the full `.tir` file and Chrono's C++ source (`ChPac02Tire.cpp`) revealed that:
1. The file sets **`LFZO = 0.81`** under `[SCALING_COEFFICIENTS]` alongside `FNOMIN = 4850 N`. Per the Pacejka specification (eq. 4.E1–4.E2a), **every** load normalization uses $F_{z0}' = \lambda_{Fz0}\cdot F_{z0} = 0.81 \times 4,850 = \mathbf{3,928.5\text{ N}}$. Consequently, at $F_z = 4,850\text{ N}$, the tire is **not** at $df_z = 0$, but at **$df_z = +0.2346$**!
2. Per Pacejka eq. 4.E3 (and TNO/MFeval), the steady-state lateral input is $\alpha^* = \tan\alpha\cdot\mathrm{sgn}(V_{cx})$ and $\gamma^* = \sin\gamma$.
3. In the MF 5.2 relaxation formulas (`ChPac02Tire.cpp`), `LFZO` enters both $F_{z0}'$ and the scaling factor of $\sigma_\alpha$ and $\sigma_\kappa$.

### Exact comparison table at $F_z = 4,850\text{ N}$ ($\gamma = 0$) [CALCULATION]
| Quantity | Round 2 (no `LFZO`, $\alpha$ rad) | **Round 3 / v3 (`LFZO = 0.81`, $\tan\alpha$)** | Difference |
|---|---|---|---|
| Scaled nominal load $F_{z0}'$ | 4,850.0 N ($df_z = 0$) | **3,928.5 N ($df_z = +0.2346$)** | −19.0% |
| Cornering stiffness $\lvert K_{y\alpha}\rvert$ | 85.02 kN/rad (1,484 N/°) | **76.96 kN/rad (1,343 N/°)** | −9.5% |
| Longitudinal stiffness $K_{x\kappa}$ | 108.17 kN | **114.28 kN** | +5.7% |
| Baseline $\mu_y$ ($D_y / F_z$) | 1.049 | **1.007** | −4.0% |
| Baseline $\mu_x$ ($D_x / F_z$) | 1.174 | **1.135** | −3.3% |
| $\lvert F_y(5^\circ)\rvert$ | 4,455 N | **4,204 N** | −5.6% |
| Lateral peak ($\alpha > 0$) | 4,906 N ($\mu = 1.012$) at 10.15° | **4,712 N ($\mu = 0.972$) at 10.57°** | −4.0% |
| Lateral peak ($\alpha < 0$, with $S_{Vy}$) | 5,268 N ($\mu = 1.086$) at −11.25° | **5,052 N ($\mu = 1.042$) at −11.83°** | −4.1% |
| Longitudinal peak | 5,693 N ($\mu = 1.174$) at $\kappa = 0.149$ | **5,507 N ($\mu = 1.135$) at $\kappa = 0.142$** | −3.3% |
| $F_x(\kappa = 0.5)$ / $F_x(\kappa = 1.0)$ | 4,761 N / 4,084 N | **4,609 N / 3,966 N** | −3.2% / −2.9% |
| Camber thrust ($\alpha = 0, \gamma = 1^\circ$) | 74.5 N | **83.9 N** | +12.6% |
| Lateral relaxation $\sigma_\alpha$ | 0.593 m | **0.536 m** | −9.6% |
| Longitudinal relaxation $\sigma_\kappa$ | 0.814 m | **1.003 m** | +23.2% |
| Static spring stiffness $\lvert K_{y\alpha}\rvert/\sigma_\alpha$ | 143.4 kN/m | **143.6 kN/m** | +0.1% (exact cancellation of `LFZO`!) |

---

## 19.3 Cross-validation of `validation/mf61.js` against 1,980 reference points [CALCULATION]

The [mf61.js](../validation/mf61.js) module implements the full steady-state MF 5.2 / 6.1 / 6.2 set ($F_{x0}, F_{y0}, M_{z0}, F_x, F_y, M_z$) following Pacejka & Besselink (2012, eq. 4.E1–4.E78), Besselink et al. (2010, A54–A60), and the `MFeval` / `MFeval.jl` conventions.

The [validate-mf61.js](../validation/validate-mf61.js) script compares `mf61.js` output against the **1,980 points** on the $(\alpha, \kappa, F_z, \gamma)$ grid published in `github.com/samvedh4502/mf61-tyre-model` (`data/mf61_reference.csv` over `data/sample.tir`, derived from `ExternData`, BSD-2):

| Compared output | Maximum absolute error | Technical note |
|---|---|---|
| **$F_{x0}$ (pure longitudinal)** | **0.0000 N** | Exact floating-point match across all 1,980 points |
| **$F_x$ (combined longitudinal)** | **0.0000 N** | Exact floating-point match across all 1,980 points |
| **$F_{y0}$ ($\gamma = 0$, `useAlphaStar = false` mode)** | **≤ 0.004 N** | The CSV reference evaluated $F_{y0}$ by passing raw $\alpha$ in radians instead of $\tan\alpha$; with $\gamma \ne 0$, the residual difference stays **≤ 0.64 N** (out of ~5,000 N, i.e., **0.01%**) |
| **$M_{z0}$ ($\gamma = 0$)** | **≤ 0.24 N·m** | Arises from minor published variants between the 2012 book and the 2010 paper in the trail $\cos\alpha'$ / `LFZO` term |

**Conclusion:** the `validation/mf61.js` evaluator is validated against an independent implementation and serves as the offline *ground truth* for generating any future preset in this knowledge base.
