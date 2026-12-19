> 📁 Research base — [index](../README.md) · Tires

# 5. Load, Pressure, Camber, Temperature, and Wear

## 5.1 Load Sensitivity (The Most Important Effect After Slip)
In MF: $\mu = p_{D1} + p_{D2}\,df_z$ (linear in $df_z$); peak force $D = \mu F_z$ keeps **increasing** with load while $p_{D2} > -p_{D1}/2$… in practice, across reasonable loads.

With the reference tire (recalculated in v3 with LFZO = 0.81; $F_{z0}' = 3,928.5$ N) **[CALCULATION]**:
| Load | $df_z$ (over $F_{z0}'$) | $\mu_y$ ($D_y/F_z$) | $\mu_x$ | Lateral Peak $\lvert F_y\rvert$ ($\alpha > 0$) | Peak $\alpha$ |
|---|---|---|---|---|---|
| 2,425 N (½ of FNOMIN) | −0.383 | 1.118 | 1.237 | 2,611 N | 9.5° |
| 4,850 N (FNOMIN) | +0.235 | 1.007 | 1.135 | 4,712 N | 10.6° |
| 9,700 N (2× FNOMIN) | +1.469 | 0.784 | 0.933 | 7,386 N (**1.57×**, not 2×) | 14.4° |

**Lateral load transfer across an axle** (4,850 N per wheel → 6,850 / 2,850 N with 2,000 N transferred):
- outside wheel: 6,062 N; inside wheel: 3,016 N; total **9,078 N** vs. 9,425 N with zero transfer → **−3.7% axle grip**.
- This is the physical mechanism behind "stiff front anti-roll bar = understeer" (see [`../02-mass-weight-inertia/02-load-transfer.md`](../02-mass-weight-inertia/02-load-transfer.md)).

> ⚠️ The linear $\mu$ approximation can cause **force** to fall with increasing load under extreme loads. The original draft (Part IX, error 5) (unverified raw archive omitted from repository) substitutes a power law, $F_{max} \propto F_z^{0.85}$. Both forms are models; the power law is numerically safer for absurd loads (jump landings), while MF linear has measured data behind it. **Recommendation:** MF linear up to $df_z = 1.5$ and power law above that **[GAME MODEL]**.

## 5.2 Cornering Stiffness vs. Load
$K_{y\alpha} \propto \sin(2\arctan(F_z/(p_{Ky2}F_{z0})))$: rises, peaks at $F_z = p_{Ky2}F_{z0}'$, and then falls. With LFZO = 0.81, the peak lies at $F_z = p_{Ky2}F_{z0}' \approx$ **7,862 N**; at 4,850 N, $K_{y\alpha} = 76.96$ kN/rad (v3-corrected values).

## 5.3 Camber
- **Camber thrust:** a tilted wheel generates lateral force toward the direction of lean even at $\alpha = 0$, just like a leaning motorcycle.
- In MF 5.2, this appears in $S_{Vy}$ ($p_{Vy3}$) and $S_{Hy}$ ($p_{Hy3}$). Evaluating the full MF for the reference tire at 4,850 N, 1° of camber at $\alpha = 0$ generates **≈ 84 N** of lateral force per wheel—about **6% of the cornering stiffness per degree** (1,343 N/°) **[CALCULATION, v3]**.
- **Camber also alters the peak:** $\mu_y \cdot (1 - p_{Dy3}\gamma^2)$. Under ADAMS convention, negative $p_{Dy3}$ indicates an increase; verify the sign with a test.
- **Why race cars run negative camber:** in cornering, body roll pushes the outside wheel toward positive camber (leaning outward). Static negative camber offsets this, keeping the tread flat on the road.
- **Motorcycles:** the 40–50° lean camber is the primary source of lateral force **[TEXTBOOK: Cossalter]**. A motorcycle model **must** include camber thrust; slip angle alone is not enough.

## 5.4 Inflation Pressure [TEXTBOOK, qualitative; MF 6.1 adds `PPX*`/`PPY*` pressure terms]
| Pressure ↑ | Effect |
|---|---|
| Vertical stiffness | ↑ (roughly linear with pressure) |
| Contact patch area | ↓ |
| Rolling resistance | ↓ |
| Cornering stiffness | Has an **optimum**: too low or too high reduces it |
| Peak $\mu$ | Slight ↓ at high pressure (smaller patch) |
| Hydroplaning | Critical speed ↑ (Horne, [`07`](07-rolling-resistance-surfaces-water.md)) |

**Pressure rises with temperature** (ideal gas, nearly constant volume):
$$p_{abs,2} = p_{abs,1}\frac{T_2}{T_1}\quad(T\ \text{in kelvin})$$
Exact example: 220 kPa gauge at 20 °C → **263.8 kPa** at 60 °C (+20%).

## 5.5 Temperature and the Grip Window
Rubber is viscoelastic: hysteresis friction peaks inside a temperature band (the "window").
**3-node game thermal model [GAME MODEL, common simulator structure]:**
| Node | Gains Heat From | Loses Heat To |
|---|---|---|
| Surface (tread) | Friction power $\lvert\vec F\cdot\vec V_s\rvert$ (W) | Air (convection $\propto v^{0.8}$), road, carcass |
| Carcass (bulk) | Hysteresis $\propto$ deflection × rolling speed | Surface, internal air |
| Internal gas | Carcass | Rim (brakes heat the rim!) |
$$m_i c_i\,\dot T_i = \sum Q_{entrando} - \sum h_{ij}(T_i - T_j)$$
Grip: $\mu(T) = \mu_{pico}\cdot\max(\mu_{min,rel},\ 1 - k_T (T_{sup} - T_{ot})^2)$.
- Parameters ($T_{ot}$, $k_T$, thermal masses) are **tuning values**, not measured here **[UNVERIFIED as real values]**.
- For a GTA-like game, temperature should only shift grip by a few percent (cold tires slightly slicker; burnouts warm them up) **[design INFERENCE]**.

## 5.6 Wear
Energy-based (Archard) model: worn volume $\propto$ friction work.
$$\Delta h_{banda} = k_w\,\lvert\vec F\cdot\vec V_s\rvert\,\Delta t$$
- Dry effect: small, until the end of tread life.
- Wet effect: **large**, because shallower grooves mean worse drainage and earlier hydroplaning ([`07`](07-rolling-resistance-surfaces-water.md)).
- Burnouts and drifts wear tires fast (high $V_s$). Usable as a gameplay mechanic **[design INFERENCE]**.
