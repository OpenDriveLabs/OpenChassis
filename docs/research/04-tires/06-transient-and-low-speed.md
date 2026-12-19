> 📁 Research base — [index](../README.md) · Tires

# 6. Transient Behavior, Low Speed, and Stationary Vehicles

> **This file solves the most common Roblox car bugs:** cars that jitter while parked, creep on slopes, spin slowly forever, or "explode" at low FPS.

## 6.1 Relaxation: Tire Force Is Not Instantaneous [TEXTBOOK: Pacejka ch. 7; Rill]
When slip angle changes, the carcass must **roll a certain distance** to deform to the new state. That distance is the **relaxation length** $\sigma$.
- Time constant: $\tau = \sigma/\lvert V_x\rvert$. With $\sigma = 0.54$ m: **27 ms at 20 m/s** (72 km/h), **270 ms at 2 m/s**.
- Published ranges for passenger tires: 0.3–0.5 m (ASME IDETC 2015 review, at 13 m/s) up to 0.5–1.5 m (Dynatune technical note). The reference MF dataset gives **0.54 m (lateral)** and **1.00 m (longitudinal)** at 4,850 N ([`01`](01-how-tires-work.md) §1.5, v3-corrected values with LFZO = 0.81).
- MF 5.2 (as in Chrono, `ChPac02Tire.cpp`): $\sigma_\alpha = p_{Ty1}\sin(2\arctan(F_z/(p_{Ty2}F_{z0}')))(1-p_{Ky3}\lvert\gamma\rvert)\,R_0\lambda_{Fz0}$; $\sigma_\kappa = F_z(p_{Tx1} + p_{Tx2}df_z)e^{-p_{Tx3}df_z}R_0/F_{z0}'$, with $F_{z0}' = \lambda_{Fz0}F_{z0}$.

## 6.2 Deflection Formulation (Solves the Stationary-Vehicle Problem)
Instead of computing slip from $V_x$, store **carcass deflection** as state variables ($u$ longitudinal, $v$ lateral, in meters):
$$\dot u = -V_{sx} - \frac{\lvert V_x\rvert}{\sigma_\kappa}u,\qquad \dot v = -V_y - \frac{\lvert V_x\rvert}{\sigma_\alpha}v$$
and feed **effective slips** $\kappa' = u/\sigma_\kappa$ and $\tan\alpha' = v/\sigma_\alpha$ into the force model ([`03`](03-force-models.md)).
- **Steady state** ($\dot u = 0$): $u = -V_{sx}\sigma/\lvert V_x\rvert$, so $\kappa' = -V_{sx}/\lvert V_x\rvert = \kappa$ ✓ (matches the definition in [`../00-methodology/units-and-conventions.md`](../00-methodology/units-and-conventions.md)).
- **Stationary vehicle** ($V_x = 0$): $\dot v = -V_y$, so deflection **accumulates** while the vehicle slides and the force acts like **a spring** of stiffness $K/\sigma$ holding the car in place. This **eliminates slope creep** without `Anchored`.
- No division by $V_x$: **zero singularities**.

**Reference tire "parked spring" stiffness:** $K_{y\alpha}/\sigma_\alpha = 76,959/0.536 =$ **143.6 kN/m per tire** (v3-corrected values).

## 6.3 Implicit Integration (Stable at Any `dt`)
Implicit Euler update for the linear ODE above:
$$v_{n+1} = \frac{v_n - V_y\,\Delta t}{1 + \lvert V_x\rvert\,\Delta t/\sigma_\alpha}$$
(likewise for $u$ with $V_{sx}$). This is **unconditionally stable**: it never diverges, even for large `dt`.

## 6.4 Clamping Deflection During Sliding (Mandatory)
If the tire is sliding (force saturated), deflection must not grow unboundedly. Otherwise, once sliding stops, the spring snaps back with a huge force and jolts the car. Rule:
$$\text{if } \lVert(C_x u/\sigma_\kappa,\ C_y v/\sigma_\alpha)\rVert > 3\mu F_z:\quad (u, v) \leftarrow (u, v)\cdot\frac{3\mu F_z}{\lVert\cdots\rVert}$$
($3\mu F_z$ is the brush model saturation point, [`03`](03-force-models.md) §3.2.)

## 6.5 Low-Speed Damping (Eliminates Stationary Bouncing)
A 143.6 kN/m spring alone will oscillate. For a 1,500 kg car on 4 tires: $\omega = \sqrt{4\cdot143,563/1500} = 19.6$ rad/s (**3.1 Hz**). Add damping that exists only at low speed:
$$F_{damp} = -c_{low}\,\vec V_s\cdot w(\lvert V_x\rvert),\qquad w = 1 - \mathrm{smoothstep}(v_1, v_2, \lvert V_x\rvert)$$
- $c_{crit}$ per corner (375 kg): $2\sqrt{143,563\cdot375} =$ **14.7 kN·s/m**. At $\zeta = 0.5$: **$c_{low} \approx$ 7.3 kN·s/m per tire**; $v_1 = 1$ m/s, $v_2 = 3$ m/s **[INFERENCE, starting point]**.
- Stability at 60 Hz: $(c/m)\Delta t = (7,332/375)/60 = 0.33 < 2$ ✓.
- Rill himself describes a smooth blend from dynamic tire force down to standstill (dynamic TMeasy); Bernard & Clover (SAE 950311, 1995) address the same low-speed issue.

## 6.6 Why Raycast Cars "Explode" at Low FPS (and the Fix)
| Cause | Mechanism | Fix |
|---|---|---|
| Direct slip ($\kappa = \ldots/\lvert V_x\rvert$) | Force $\propto K/V$ → giant effective "damper" at low speed → explicit step goes unstable | **Relaxation** (6.2) |
| Wheel spin ($\Omega$) with large step | Wheel-tire frequency ~19 Hz ([`02`](02-kinematics-and-slip.md) §2.5) | **Substeps** 4–8× or semi-implicit $\Omega$ |
| Variable `dt` (per frame) | Physics changes with FPS | **Fixed timestep** (`BindToSimulation`, 60 Hz) + internal substeps |
| Stiff suspension spring + large `dt` | Wheel hop frequency ~13 Hz | Substep vertical dynamics too, or omit unsprung mass ([`../03-suspension/01-fundamentals-and-formulas.md`](../03-suspension/01-fundamentals-and-formulas.md)) |

## 6.7 Brakes and Locked Wheels
- Brakes are a **friction torque on the wheel**, never a direct force on the chassis (otherwise wheels cannot lock and ABS cannot engage). See [`../08-brakes-and-electronics/01-brakes-abs-tcs-esc.md`](../08-brakes-and-electronics/01-brakes-abs-tcs-esc.md).
- With a locked wheel ($\Omega = 0$), the brush model with denominator $V_r = \max(\lvert\Omega\rvert R, v_{min})$ produces force $\mu F_z$ **opposite to sliding**. With relaxation, deflection saturates and Rule 6.4 keeps it bounded.
- **Parked car with handbrake:** $\Omega = 0$ and $V_x \approx 0$ → force comes purely from deflection (spring + damping) → the car stays parked on a slope as long as $m g \sin\theta < \sum\mu F_z$.
