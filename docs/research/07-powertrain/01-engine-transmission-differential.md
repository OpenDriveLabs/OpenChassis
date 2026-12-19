> 📁 Research base — [index](../README.md) · Powertrain
> Related raw unverified archive material omitted from repository.

# 1. Engine, Clutch, Transmission, Differential, and Drivetrain

## 1.1 Torque chain [TEXTBOOK: Gillespie ch. 2]
$$T_{wheel} = T_{engine}(\omega_e, \text{throttle})\cdot i_g\cdot i_f\cdot\eta,\qquad \omega_e = \omega_{wheel}\,i_g\,i_f\ \ (\text{locked clutch})$$
- $P = T\omega$ (W, with $\omega$ in rad/s; rpm × $\pi$/30 = rad/s).
- Efficiency $\eta$ ≈ 0.85–0.92 for modern manual/automatic transmissions **[TEXTBOOK, range]**.
- **Example:** 300 N·m, 1st gear = 3.6, final drive = 3.9, $\eta$ = 0.9, $R$ = 0.33 m → $F$ = **11.5 kN** at the wheel, which is 1.76× the static rear-axle load (6,540 N) → **a 300 N·m RWD car spins its rear tires in 1st gear** at full throttle, consistent with easy muscle-car burnouts in GTA.
- Speed in 6th gear (0.75) at 6,500 rpm: **276 km/h** (no drag); drag ([05-aerodynamics/01-how-it-works.md](../05-aerodynamics/01-how-it-works.md)) determines whether the car can actually reach it.

## 1.2 Engine torque curve [GAME MODEL with TEXTBOOK shape]
- Represent $T_{max}(\text{rpm})$ with a 6–10 point lookup table (linear or spline interpolation).
- **Throttle:** $T = \text{throttle}\cdot T_{max}(\omega) - (1 - \text{throttle})\cdot T_{\text{engine brake}}(\omega)$; engine braking ≈ 10–20% of $T_{max}$, rising with rpm.
- Idle: PI controller holding ~800 rpm; rev limiter: fuel cut above redline (produces the audible "popping"/bounce).
- **Engine inertia:** $I_e\dot\omega_e = T_e - T_{clutch}$ ([02-mass-weight-inertia/03-inertia.md](../02-mass-weight-inertia/03-inertia.md) §3.4).

**Typical curve shapes** [INFERENCE, qualitative]:
| Engine | Shape |
|---|---|
| Naturally aspirated sporty | Torque builds toward high rpm, peaking near 70–80% of redline |
| Modern turbo | Broad torque plateau from low rpm (with optional turbo lag) |
| Classic V8 (muscle) | Strong low-end torque, drops off early |
| Electric | Constant torque up to base speed, then constant power ($T = P/\omega$); single-speed (1 gear) |
| Diesel | Strong low-end torque, low redline |

## 1.3 Clutch (model that does not blow up)
Clutch = friction coupling between engine and transmission, with torque capacity $T_{c,max} = \text{pedal}\cdot T_{cap}$.
- If $\lvert T_{\text{req to lock}}\rvert \le T_{c,max}$: **locked** (engine and wheel rotate together; solve as one rigid body with summed reflected inertia).
- Otherwise: **slipping**, with $T_c = T_{c,max}\,\mathrm{sgn}(\omega_e - \omega_{\text{input}})$.
- A "spring-damper" clutch model is simple but **stiff**: at 60 Hz it requires substeps ([04-tires/02-kinematics-and-slip.md](../04-tires/02-kinematics-and-slip.md) §2.5). The stateful locked/slipping model is unconditionally stable.

## 1.4 Torque converter (classic automatic) [TEXTBOOK]
- Capacity: $T_{pump} = (\omega_e/K)^2$, with factor $K$ (rpm/$\sqrt{\text{lb}\cdot\text{ft}}$ in manufacturer catalogs).
- Torque multiplication up to ~2× at *stall* (stationary turbine), tapering to 1 at the coupling point.
- In-game, this provides brake-release "creep" and smooth automatic launches.

## 1.5 Automatic shift logic [GAME MODEL]
- Upshift: rpm > threshold(throttle), where the threshold ranges from ~45% (light throttle) to ~95% of redline (wide-open throttle).
- Downshift: rpm after downshift < redline × 0.9 **and** (kickdown or rpm < minimum).
- **Hysteresis** and a minimum cooldown between shifts (0.3–0.8 s) prevent gear hunting.
- Shift duration: 0.1–0.4 s torque cut (the shift jolt felt in GTA).

## 1.6 Differentials [TEXTBOOK: Milliken ch. 20]
| Type | Rule | Behavior |
|---|---|---|
| **Open** | **Equal torque** to both wheels | The lower-grip wheel limits both (one wheel spinning, car stuck) |
| **Locked** (*spool*) | **Equal speed** | Maximum traction; pushes the nose straight in corners (understeer) and chirps/scrubs tires during low-speed maneuvers |
| **Clutch-pack LSD (Salisbury)** | Transfers torque up to $T_{lock}$ (preload + ramp × input torque) | Good for drifting |
| **Torsen** | Torque bias ratio (TBR) up to ~2–4:1 | Requires **some** load on the lighter wheel |
| **Viscous** | Torque ∝ speed difference | Progressive |
| **Active / e-diff** | Software-controlled | Can rotate the car (*torque vectoring*) |

**Unified model [GAME MODEL]:** locking torque = $\min(T_{lock,max},\ k_{visc}\,\lvert\Delta\omega\rvert + T_{pre} + k_{ramp}\lvert T_{in}\rvert)$ applied as a coupling between the two wheels, using the same locked/slipping logic as the clutch.

## 1.7 All-wheel drive (AWD)
- Center differential: fixed split (e.g., 40/60) or on-demand (FWD that sends torque rearward when the front slips).
- GTA V provides `fDriveBiasFront` (0 = RWD, 1 = FWD, intermediate = AWD) **[RAGE-DATA]**.

## 1.8 Recommended per-step integration order
1. Read inputs (throttle, brake, gear).
2. Engine: $T_e(\omega_e)$.
3. Clutch/torque converter → transmission input torque.
4. Differentials → **drive** torque per wheel.
5. Per wheel: sum brake torque and previous-step tire force **or** solve implicitly ([04-tires/02-kinematics-and-slip.md](../04-tires/02-kinematics-and-slip.md) §2.5).
6. Integrate each wheel's $\Omega$ (substeps) and feed back $\omega_e$.
