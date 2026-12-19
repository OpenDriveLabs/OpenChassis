> 📁 Research base — [index](../README.md) · Tires

# 2. Wheel Kinematics and Slip Definitions

> Axis and sign conventions: [`../00-methodology/units-and-conventions.md`](../00-methodology/units-and-conventions.md). This file covers the "why" and the pitfalls.

## 2.1 Contact Point Velocity
In Roblox, treating the chassis as a rigid body with linear velocity $\vec v_{cm}$ and angular velocity $\vec\omega$:
$$\vec v_{contato} = \vec v_{cm} + \vec\omega \times (\vec r_{contato} - \vec r_{cm})$$
(This is what `BasePart:GetVelocityAtPosition()` returns; it is *thread-safe* and has *simulation access* **[ROBLOX-DOCS]**. Even so, computing it manually from `AssemblyLinearVelocity`, `AssemblyAngularVelocity`, and `AssemblyCenterOfMass`, read **once per step**, avoids 4 API calls per wheel and keeps the core pure and testable.)

Project onto the wheel frame (forward $\hat e_x$, left $\hat e_y$, both in the ground plane):
$$V_x = \vec v_{contato}\cdot\hat e_x,\qquad V_y = \vec v_{contato}\cdot\hat e_y$$

## 2.2 Slip Ratio $\kappa$: What It Actually Means
$$\kappa = \frac{\Omega R_e - V_x}{\lvert V_x\rvert}$$
| Condition | $\Omega R_e$ vs. $V_x$ | $\kappa$ |
|---|---|---|
| Free rolling | equal | 0 |
| Accelerating (drive) | greater | > 0 ($\kappa = 0.15 \approx$ peak on dry asphalt) |
| Braking | smaller | < 0 |
| Locked wheel | $\Omega = 0$ | −1 |
| Stationary burnout | $V_x = 0$ | **$\infty$**: the definition breaks down |

## 2.3 Slip Angle $\alpha$
$$\alpha = \arctan\frac{-V_y}{\lvert V_x\rvert}$$
The angle between where the wheel is pointing and where the contact patch is actually heading. Normal cornering: 1–4°; at the limit on a sport tire: 6–11° (the reference tire peaks at 10.6°); drifting: 20–40°+ **[TEXTBOOK / calculation]**.

## 2.4 The Divide-by-Zero Problem (and the 4 Practical Solutions)
As $V_x \to 0$, $\kappa$ and $\alpha$ blow up, causing the car to **jitter at rest**, **creep on slopes**, or **spin endlessly**. Solutions, from simplest to most robust:
1. **Floored denominator:** $\lvert V_x\rvert \to \max(\lvert V_x\rvert, v_{min})$ with $v_{min} \approx 0.5$–$2$ m/s. Simple and removes the singularity, but makes the model "mushy" at low speed **[GAME MODEL]**.
2. **"Theoretical" slip using rolling speed** (brush model and TMeasy): denominator $\max(\lvert\Omega R_e\rvert, v_{min})$, or $\lvert\Omega\rvert R_e + v_N$ (Rill). Force direction remains opposite to sliding, even with a locked wheel **[TEXTBOOK]**.
3. **Relaxation (carcass deflection as a state variable):** at zero speed, the force comes from a **spring** (deflection) rather than from a slip ratio. Eliminates slope creep and jitter. **This is the recommended solution** ([`06`](06-transient-and-low-speed.md)).
4. **Bristle static friction (LuGre):** friction model with an internal state. Robust, but more expensive **[TEXTBOOK]**.

## 2.5 Wheel Rotational Dynamics
$$I_w\,\dot\Omega = T_{motor} - T_{freio}\,\mathrm{sgn}(\Omega) - F_x R_e - T_{rr}$$
- $I_w$: inertia of wheel + tire + part of the axle (kg·m²). Chrono sedan tire: **0.679 kg·m²** about the spin axis alone; a complete passenger wheel assembly is roughly ~1 kg·m² **[INFERENCE]**.
- $T_{rr} = C_{rr} F_z R_e$: rolling resistance ([`07`](07-rolling-resistance-surfaces-water.md)).
- **Braking is friction:** it cannot reverse the wheel's rotation direction. Implement it with a *clamp* (apply brake torque only up to the amount that brings $\Omega$ to zero on that step).

**Numerical stability (critical):** the wheel ↔ tire coupling is **stiff**. With the force coming from carcass deflection ([`06`](06-transient-and-low-speed.md)), the wheel's natural frequency is approximately
$$\omega_n \approx \sqrt{\frac{K_{x\kappa} R_e^2}{\sigma_\kappa I_w}}$$
With the corrected reference values ($K = 114$ kN, $R_e = 0.33$ m, $\sigma_\kappa = 1.0$ m, $I = 1$ kg·m²): $\omega_n \approx \sqrt{114283\cdot0.109/1.0} \approx 111$ rad/s **(17.7 Hz)**. Explicit integration requires $\Delta t < 2/\omega_n \approx 18$ ms—**right on the edge** at 60 Hz (16.7 ms), leaving no margin when load or $K$ rises ($K_{x\kappa}$ reaches 305 kN at 2× load). The test in [`../10-luau-architecture/05-tests-and-validation.md`](../10-luau-architecture/05-tests-and-validation.md) demonstrated real instability with 1 substep.
**Conclusion [INFERENCE]:** integrate wheel + tire with **4–8 internal substeps** inside the 60 Hz step (240–480 Hz), or use semi-implicit integration for $\Omega$. Without relaxation, direct slip makes the effective stiffness at low speed even higher ($\propto K/V$) and blows up at 60 Hz. See [`../09-roblox-engine/01-solver-timestep-and-fixed-simulation.md`](../09-roblox-engine/01-solver-timestep-and-fixed-simulation.md).

## 2.6 Ackermann, Camber, and Toe in the Wheel Frame
- **Steer:** rotate the chassis frame vectors $\hat e_x, \hat e_y$ by the steer angle $\delta$ before projecting. Each wheel has its own $\delta$ (Ackermann, see [`../06-steering/01-geometry-and-power-steering.md`](../06-steering/01-geometry-and-power-steering.md)).
- **Toe:** adds to $\delta$, signed per side.
- **Camber $\gamma$:** does not change the $V_x, V_y$ projection; it enters the force model as **camber thrust** ([`05`](05-load-pressure-camber-temperature.md)).
