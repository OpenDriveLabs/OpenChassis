> 📁 Research base — [index](../README.md) · Aerodynamics

# 1. How Aerodynamics Works on a Car

## 1.1 Where the forces come from
A car pushes air to the sides and upward. The air exerts the following on the body:
1. **Pressure:** high at the front (stagnation point, windshield) and low over the roof and rear. The **wake** behind the car—a turbulent low-pressure zone—"pulls" the car backward. This is the largest share of automotive drag (**form drag**).
2. **Viscous (skin) friction** on the surface: a smaller share on passenger cars (larger on long trucks).
3. **Lift:** air accelerates over the curved roof and pressure drops, so **road cars generate positive lift** (unloading the tires at high speed) **[TEXTBOOK: Hucho]**. Spoilers, wings, diffusers, and flat floors reverse this (**downforce**).

## 1.2 Equations (all in the vehicle frame, using **air-relative** velocity)
Dynamic pressure: $q = \tfrac12\rho V^2$ (Pa), with $\rho$ = 1.225 kg/m³ (ISA, 15 °C, sea level).

| Force/moment | Formula | Sign |
|---|---|---|
| Drag | $F_D = q\,C_D\,A$ | Opposite to $\vec V_{rel}$ |
| Lift | $F_L = q\,C_L\,A$ | $C_L > 0$: upward (unloads tires); $C_L < 0$: downforce |
| Lateral (side) force | $F_S = q\,C_S(\beta)\,A$ | With aerodynamic yaw/crosswind angle $\beta$ |
| Pitching moment | $M_P = q\,C_{M}\,A\,L$ | Sets the front/rear downforce split |
| Yawing moment | $M_Y = q\,C_{N}(\beta)\,A\,L$ | Instability in crosswinds |

$A$ = frontal area (m²). The product $C_D A$ (**drag area**) is what matters: two cars with the same $C_D A$ experience the same drag force.

**Per-axle downforce/lift split** (what matters for handling balance):
$$F_{L,f} = q\,A\,C_{L,f},\qquad F_{L,r} = q\,A\,C_{L,r},\qquad C_L = C_{L,f} + C_{L,r}$$
Apply each component **over its corresponding axle** (or apply the total force at the *center of pressure*). Applying a single force at the CG loses the pitch/balance effect.

## 1.3 Example car numbers ($C_D$ = 0.30, $A$ = 2.2 m² → $C_DA$ = 0.66 m²; $m$ = 1,500 kg; $C_{rr}$ = 0.010)
Calculated in this research:

| Speed | Drag | Power required for drag alone |
|---|---|---|
| 100 km/h | **312 N** | **8.7 kW** |
| 200 km/h | **1,248 N** | **69 kW** (×8: power ∝ $V^3$) |

- Drag = rolling resistance at **≈ 69 km/h**. Above that, aerodynamic drag dominates.
- **Top speed** (wheel-power equilibrium, ignoring rev limiter/gearing): with 150 kW at the wheels → **253 km/h**; with 300 kW → **321 km/h**. Doubling power only yields +27% top speed (cube root).
- Coasting deceleration in neutral at 100 km/h: (312 + 147)/1,500 = **0.31 m/s²**.

## 1.4 Top speed from power (useful for calibrating in-game cars)
$$P_{wheel} = \left(\tfrac12\rho C_DA\,V^3\right) + C_{rr}\,m g\,V$$
Solve using Newton's method or bisection. For a game vehicle with a target $V_{max}$ and known power, **$C_DA$ is what closes the equation**. Do not add an artificial "speed cap": let drag limit top speed, and the car will naturally have the right acceleration taper near the top end.

## 1.5 Air density
- Ideal gas: $\rho = p/(R_{air}T)$, with $R_{air}$ = 287.05 J/(kg·K) **[TEXTBOOK]**.
- Altitude: decays roughly exponentially; at ~1,500 m, $\rho$ ≈ 1.06 kg/m³ (−13%) **[TEXTBOOK, standard atmosphere]**.
- Roblox's `Workspace.AirDensity` also decays with Y: 5% of the ground-level value at 100,000 studs **[ROBLOX-DOC]**. For a city game, use constant $\rho$.
