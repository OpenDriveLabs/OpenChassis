> 📁 Research base — [index](../README.md) · Brakes and electronics
> Related raw unverified archive material omitted from repository.

# 1. Brakes, ABS, Traction Control, and ESC

## 1.1 Disc brake [TEXTBOOK: Gillespie ch. 3; Limpert, *Brake Design and Safety*]
$$T_{brake} = 2\,\mu_{pad}\,p\,A_{piston}\,r_{ef}\,n_{calipers}$$
- $\mu_{pad}$ ≈ 0.35–0.45; $r_{ef}$ = effective disc radius; the factor of 2 accounts for both pad faces.
- **For games**, specify the **maximum torque per axle** directly. Example (1,500 kg, 1 g, 70% front, $R$ = 0.33 m): **1,700 N·m per front wheel** and **730 N·m per rear wheel**.
- Braking acts as **torque on the wheel**, not a direct force on the chassis ([04-tires/06-transient-and-low-speed.md](../04-tires/06-transient-and-low-speed.md) §6.7).

## 1.2 Brake bias (braking distribution)
Ideal brake distribution (both axles reach lockup simultaneously) for deceleration $a_x$ (in g):
$$\frac{F_{x,f}}{F_{x,total}} = \frac{b + h\,a_x}{L}$$
Example: **65.7%** at 0.5 g and **75.9%** at 1.0 g. That is why road cars use 65–75% front bias; more rear bias than ideal = **rear locks first = spinout** (unstable). A proportioning valve / EBD corrects for this **[TEXTBOOK]**.

## 1.3 ABS
Goal: keep longitudinal slip near peak ($\kappa$ ≈ −0.10 to −0.15; on the v3 reference tire, the peak is at $\kappa$ = 0.142) to brake hard **and** retain steering authority.

**Game controller [GAME MODEL, simplified standard-literature logic]:**
- If $\kappa < \kappa_{target} - \text{hysteresis}$ (slipping too much): release brake pressure (−) briefly.
- If $\kappa > \kappa_{target}$: ramp pressure up (+) at a limited rate.
- Real-world cycling frequency: **~4–15 Hz** **[TEXTBOOK, range]**. At 60 Hz, one cycle spans 4–15 steps (works cleanly).
- Disable below ~2 m/s (slip becomes ill-defined) and lock normally to come to a stop.
- Smoother alternative: a **PI** regulator driving brake torque from the $\kappa$ error.

## 1.4 Traction Control System (TCS)
The same control law with positive $\kappa$ (target ~0.10–0.15): cuts engine torque (fast) and/or brakes the spinning wheel (simulating a "brake-based LSD").
**In GTA:** sports cars and muscle cars without TCS—with easy burnouts—are part of their identity. Make TCS a **per-vehicle option** **[INFERENCE, design]**.

## 1.5 Electronic Stability Control (ESC)
Reference yaw rate from the bicycle model ([06-steering/01-geometry-and-power-steering.md](../06-steering/01-geometry-and-power-steering.md) §1.3), friction-limited:
$$r_{ref} = \frac{V\,\delta}{L + K_{us}V^2/g},\qquad \lvert r_{ref}\rvert \le \frac{\mu g}{V}$$
- **Oversteer** ($\lvert r\rvert > \lvert r_{ref}\rvert$, same sign): brake the **outer front wheel**.
- **Understeer** ($\lvert r\rvert < \lvert r_{ref}\rvert$): brake the **inner rear wheel** and cut throttle torque.
- Also limit chassis **sideslip angle** $\beta$ (e.g., $|\beta|$ < 5–8°).
- Implementation: P/PD controller on yaw-rate error → corrective yaw moment → allocated as per-wheel brake torque (each wheel generates ±$F_x\,t/2$ yaw moment).

## 1.6 Handbrake
High torque applied to the **rear axle only**, with ABS disabled. Locks the rear wheels → via combined slip ([04-tires/04-combined-slip.md](../04-tires/04-combined-slip.md)), the rear loses lateral grip → **rotation**. This is the core drift / J-turn / U-turn mechanic in GTA.

## 1.7 Temperature and fade [GAME MODEL]
$m_d c_d \dot T_d = T_{brake}\lvert\Omega\rvert - h_d A_d (T_d - T_{amb})$; $\mu_{pad}(T)$ drops above ~500–600 °C (typical street-pad range: **[UNVERIFIED]** for exact numbers). Visual: glowing brake rotor above ~600 °C.
