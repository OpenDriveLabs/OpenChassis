> 📁 Research knowledge base — [index](../README.md) · Tires

# 15. Motorcycle and two-wheel tires (lean angles up to 55–60°)

## 15.1 Why a car tire model fails on a motorcycle [TEXTBOOK: Cossalter, *Motorcycle Dynamics*; Pacejka ch. 11]
On a car, camber $\gamma$ rarely exceeds $\pm 4^\circ$, and ~95% of lateral force comes from *slip angle* $\alpha$. On a motorcycle:
1. To balance centrifugal force in a $1.0\,g$ turn, the bike **must lean $\gamma = \arctan(a_y/g) \approx 45^\circ$** (reaching 55–60° in MotoGP).
2. A motorcycle tire cross-section is **toroidal** (crown radius $\rho_t \approx 0.06\text{–}0.10\text{ m}$, versus a flat tread on a car) so the contact patch stays smooth while leaning.
3. In steady-state motorcycle cornering, **70% to 90% of the lateral force comes from *camber thrust***, while *slip angle* $\alpha$ remains small (1–4°) **[TEXTBOOK: Cossalter ch. 2]**.

## 15.2 Toroidal geometry: contact migration and $R_e$ variation [TEXTBOOK: Cossalter]
Let $R_0$ be the maximum radius at the center plane ($\gamma = 0$) and $\rho_t$ the transverse crown curvature radius (m). When the wheel leans by angle $\gamma$ (rad):
- The geometric contact point migrates **laterally** toward the inside of the turn by $\Delta y_c = \rho_t\sin\gamma$ and **rises** relative to the rim:
$$R(\gamma) = R_0 - \rho_t(1 - \cos\gamma)\ \ [\text{m}]$$
- **Calculated example [CALCULATION]:** `180/55 ZR17` rear tire ($R_0 \approx 0.315\text{ m}$, $\rho_t \approx 0.090\text{ m}$) leaned at $\gamma = 45^\circ$:
  - Rolling radius drops to $0.315 - 0.090(1 - 0.7071) = \mathbf{0.2886\text{ m}}$ (**−8.4%**!).
  - Observable real-world consequence: when leaning the bike at constant speed, **engine RPM rises by ~8%** because the effective radius shrunk (equivalent to shortening the gear ratio mid-corner!).

## 15.3 Lateral force model for large camber angles (MF-MCTyre / game extension)
In the MF-MCTyre formulation (Pacejka ch. 11, De Vries & Pacejka 1998), $\gamma^* = \sin\gamma$ (or clamped $\tan\gamma$) is used because the linear approximation breaks down at $\gamma = 45^\circ$, and lateral force adds the slip-angle component to the camber component under the same friction ceiling $\mu F_z$:
$$F_{y,\text{lin}} = C_\alpha\tan\alpha + C_\gamma\sin\gamma\ \ [\text{N}]$$
where on motorcycle tires $C_\gamma \approx (0.8\text{ to }1.1)\,F_z$ per radian (so $C_\gamma\sin\gamma \approx F_z\tan\gamma$ nearly balances the gravitational/centrifugal component on its own, requiring only a small additional $\alpha$!) **[TEXTBOOK: Cossalter]**.
- **Coupling with the brush model (`03` §3.2) [GAME MODEL]:** simply add an equivalent camber lateral slip $\sigma_{y,\gamma} = \frac{C_\gamma}{C_\alpha}\sin\gamma$ before computing saturation $u$, guaranteeing that **under full sliding ($u \ge 1$) the resultant $(F_x, F_y)$ never exceeds $\mu F_z$** (braking or accelerating hard at 45° lean starves lateral grip and triggers a *lowside* / *highside* naturally!).

## 15.4 Stand-up torque under braking while leaned [TEXTBOOK: Cossalter ch. 6; Foale]
Because of the front tire crown radius $\rho_t$ (~0.06 m), when the bike leans by $\gamma$, the contact patch sits **offset laterally** by $\rho_t\sin\gamma$ relative to the center plane and the steering axis:
- A front braking force $F_{x,f} < 0$ acts outside the symmetry plane, creating a **steering torque** $\Delta M_{\text{steer}} \approx \lvert F_{x,f}\rvert\,\rho_{t,f}\sin\gamma\cos\varepsilon$ (where $\varepsilon$ is the caster/*rake* angle) that **turns the handlebars into the corner**, abruptly standing the bike up and running it wide!
- Reproducing 30–50% of this effect in a game delivers the exact authentic feel of real motorcycles (braking hard mid-corner stands the bike up).

## 15.5 Implementation summary for motorcycles in Roblox (`01-gta6-reference/03-rage-handling-meta.md` + `06-steering/01-geometry-and-power-steering.md` §1.6) [GAME MODEL]
1. Use a `Spherecast` (or world-plane ray) accounting for the geometric shortening $R(\gamma)$ so the wheel neither sinks nor floats when leaned.
2. Fold $C_\gamma\sin\gamma$ into the tire's combined-slip budget (`Tire/Brush`) so excess throttle on corner exit reduces $F_y$ (rear slides out).
3. Balance the bike with a PD lean/counter-steer controller (like Jolt Physics' `MotorcycleController`, `11-references/02-open-source.md`) combined with rider longitudinal CG shift for *wheelies* and *stoppies* (RAGE's `CBikeHandlingData`).
