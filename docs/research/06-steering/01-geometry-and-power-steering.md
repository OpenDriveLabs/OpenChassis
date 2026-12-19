> 📁 Research base — [index](../README.md) · Steering
> Related raw unverified source material omitted from repository.

# 1. Steering Geometry, Understeer/Oversteer, and Game Power Steering

## 1.1 Ackermann [TEXTBOOK: Gillespie ch. 6]
For slip-free cornering, both front wheels must point toward the same turn center:
$$\cot\delta_o - \cot\delta_i = \frac{t}{L}$$
Example ($t$ = 1.55 m, $L$ = 2.70 m): inner wheel at 35° → outer wheel at **26.5°**.
- **% Ackermann:** 100% = ideal geometry; 0% = parallel wheels; negative = anti-Ackermann (race cars, where the more heavily loaded outer tire needs a larger slip angle $\alpha$).
- **Implementation:** from the "mean" steer angle $\delta$, compute $\delta_i$ and $\delta_o$ using an Ackermann factor $k_A$ ∈ [0, 1]: $\delta_{i,o} = \mathrm{lerp}(\delta,\ \delta_{ack,i/o},\ k_A)$.

## 1.2 Steering ratio
- Steering-wheel-to-road-wheel ratio: **12:1 to 18:1** on passenger cars; **2.5–3.5 turns** lock-to-lock **[TEXTBOOK]**.
- Maximum road-wheel angle is around **30–40°** on passenger cars. Minimum turning radius: $R \approx L/\sin\delta_o$ + half the track width.

## 1.3 Understeer gradient and characteristic speed [TEXTBOOK: Gillespie, bicycle model]
$$\delta = \frac{L}{R} + K\,\frac{a_y}{g},\qquad K = \frac{W_f}{C_{\alpha f}} - \frac{W_r}{C_{\alpha r}}\ \ (\text{rad})$$
($W$ = axle weight in N; $C_\alpha$ = **axle** cornering stiffness, N/rad).
- $K > 0$: understeer (stable). $K < 0$: oversteer, with critical speed $V_{crit} = \sqrt{gL/(-K)}$, above which the car is unstable.
- Example (front tires 77 kN/rad per wheel = 154 kN/rad axle, rear 85 kN/rad per wheel = 170 kN/rad axle, v3): $K$ = 0.0146 rad = **0.84°/g**; characteristic speed $V_{char} = \sqrt{gL/K}$ = **153 km/h**, which is the speed of peak yaw gain.
- Steady-state yaw-rate gain: $\dfrac{r}{\delta} = \dfrac{V/L}{1 + K V^2/(gL)}$.

## 1.4 Caster, mechanical trail, and self-aligning torque
- **Caster** (backward inclination of the kingpin axis) creates a **mechanical trail** $t_m$; the self-centering torque on the steering wheel is $M = F_y(t_m + t_p)$, where $t_p$ is pneumatic trail ([04-tires/03-force-models.md](../04-tires/03-force-models.md) §3.4.5).
- **For force feedback and self-centering steering**, use this torque. The drop in $t_p$ near peak $F_y$ is the limit-of-grip cue that drivers feel.

## 1.5 Gamepad/keyboard steering (the "secret" of GTA-style games) [GAME MODEL]
An analog stick jumps from 0 to 100% in ~50 ms. If it mapped directly to 35° of road-wheel angle, at 100 km/h the car would demand an impossible $a_y$, saturate the front tires, and **plow or spin**. Open-world games filter steering input:
1. **Speed-sensitive steer limit based on target slip angle:**
$$\delta_{max}(V) = \arctan\!\left(\frac{L\,a_{y,target}}{V^2}\right) + \alpha_{peak}\cdot k$$
   with $a_{y,target}$ ≈ 0.95 g: **1.9°** at 100 km/h and **19.9°** at 30 km/h (geometric term only, calculated in this research). Add ~$\alpha_{peak}$ (7–10°) so the car can reach the tire's peak grip.
2. **Rate-limited steering** (°/s), faster when returning to center than when steering into a turn.
3. **Assisted countersteer:** when the car slides (chassis sideslip angle $\beta$ > threshold), the steering "center" shifts to align the front wheels with the velocity vector: $\delta_{center} = \beta$ (clamped). This is the foundation of "approachable" arcade/simcade drifting.
4. **Stick response curve:** $s' = \mathrm{sgn}(s)\lvert s\rvert^{1.5}$ gives fine precision near center.
> GTA V/RDR use heavily assisted, speed-dependent steering (player observation, **[GUIDE]**). Internal details of GTA 6 are not public.

## 1.6 Motorcycles: countersteering and lean
On a motorcycle, to turn right the rider briefly steers **left**, the bike leans right, and then steers right (*countersteering*) **[TEXTBOOK: Cossalter]**. In a game, the player controls the **target lean angle**, and a controller (PD) produces the steer angle that achieves it. Lateral force comes from camber + slip ([04-tires/05-load-pressure-camber-temperature.md](../04-tires/05-load-pressure-camber-temperature.md) §5.3).
