> 📁 Research base — [index](../README.md) · Mass and weight

# 1. Mass, Weight, Center of Gravity, and Distribution

## 1.1 Mass vs. Weight (the Most Expensive Confusion in Roblox)
- **Mass** $m$ (kg): resistance to acceleration. Enters $F = ma$ and rotational inertias.
- **Weight** $W = mg$ (N): gravitational force. Depends on $g$, and $g$ in Roblox is **not 9.81** by default (`00-methodology/units-and-conventions.md` §2).
- To get the "heavy GTA car" feel, what creates that sensation is **mass** (inertia in corners and collisions) combined with **load transfer** (the body squats and dives). Higher gravity only makes everything feel "glued down and stiff."

## 1.2 Reference Masses (Order of Magnitude) [INFERENCE from manufacturer spec sheets; verify the specific model]
| Class | Curb mass (kg) | Typical F/R distribution |
|---|---|---|
| Compact FWD | 1,100–1,300 | 60–64 / 36–40 |
| Mid-size sedan | 1,400–1,600 | 55–60 / 40–45 |
| Front-engine RWD sports car | 1,400–1,700 | 50–53 / 47–50 |
| Mid-engine sports car | 1,300–1,600 | 40–45 / 55–60 |
| Muscle car | 1,600–1,900 | 54–57 / 43–46 |
| Full-size SUV / pickup | 2,200–2,800 | 52–57 / 43–48 |
| Van | 2,000–2,500 | 50–55 / 45–50 |
| Sport motorcycle (without rider) | 180–210 | ~50 / 50 |

## 1.3 Static Axle Loads [TEXTBOOK: Gillespie ch. 2]
$a$ = distance from front axle to CG; $b$ = from CG to rear axle; $L = a + b$ (wheelbase).
$$F_{zf} = mg\frac{b}{L},\qquad F_{zr} = mg\frac{a}{L}$$
**Reference car used throughout this base:** $m$ = 1,500 kg, $L$ = 2.70 m, $a$ = 1.20 m, $b$ = 1.50 m, $h$ = 0.55 m, track $t$ = 1.55 m.
→ $F_{zf}$ = **8,175 N** (55.6%), $F_{zr}$ = **6,540 N**; per wheel: 4,088 / 3,270 N.

## 1.4 Center-of-Gravity Height
| Vehicle | Typical $h_{CG}$ [INFERENCE, literature ranges] |
|---|---|
| Low sports car | 0.40–0.48 m |
| Sedan | 0.50–0.58 m |
| SUV | 0.65–0.75 m |
| Tall van / light truck | 0.80–1.0 m |

**Real-world measurement (axle-raising method)** [TEXTBOOK: Gillespie; Milliken]: raise the rear axle so the car pitches by θ and measure the front axle load increase $\Delta F_{zf}$:
$$h = R_l + \frac{L\,\Delta F_{zf}}{mg\tan\theta}$$
($R_l$ = loaded radius). In Roblox you don't need to measure it: `AssemblyCenterOfMass` returns the CG directly **[ROBLOX-DOC]**. Still, this method is useful for cross-checking a model against real-world data.

## 1.5 Rollover Threshold (Static Stability Factor) [NHTSA, *SSF*]
$$SSF = \frac{t}{2h}\qquad\Rightarrow\qquad \text{rigid car tips over when } a_y/g > SSF$$
| Example | t (m) | h (m) | SSF |
|---|---|---|---|
| Sports car | 1.58 | 0.45 | 1.76 |
| Reference sedan | 1.55 | 0.55 | 1.41 |
| SUV | 1.60 | 0.72 | 1.11 |
| Tall van | 1.70 | 0.85 | 1.00 |
- SSF treats the car as a rigid body. Suspension roll shifts the CG outward and lowers the real rollover threshold by ~5–15% **[TEXTBOOK, qualitative]**.
- Because tires rarely exceed μ ≈ 1.0–1.1, low cars do not roll over on flat pavement. **SUVs and vans do roll over** if tripped (curb, wheel digging into dirt). In a GTA-like game, this gives you authentic SUV curb-trip rollovers for free.
- **Roblox pitfall:** if heavy decorative parts raise the CG too high, the car flips constantly. Fix this with `Massless` on visual parts (`04-mass-in-roblox.md`).

## 1.6 Unsprung Mass
Wheel + tire + brake + knuckle + half of arms, springs, and dampers. On passenger cars this is **~30–50 kg per corner** **[INFERENCE]**.
- It sets the **wheel hop** frequency: $f_{hop} = \frac{1}{2\pi}\sqrt{(k_s + k_t)/m_u}$. With $k_s$ = 30 kN/m, $k_t$ = 280 kN/m, and $m_u$ = 40 kg: **14.0 Hz**.
- Body mode (*ride*): $f_{ride} = \frac{1}{2\pi}\sqrt{k_s/m_{s,\text{corner}}}$ = $\sqrt{30000/335}/2\pi$ = **1.5 Hz** (comfort sedan: 1.0–1.5 Hz; sports car: 1.5–2.5 Hz) **[TEXTBOOK: Milliken]**.
- **Game decision:** simulating $m_u$ as its own state requires a timestep smaller than 1/(10·14 Hz) ≈ 7 ms. Since a 60 Hz step is 16.7 ms, **either** sub-step the vertical axis **or** treat the wheel as massless (the suspension becomes a spring + damper directly to the ground, in series with the tire) — see `03-suspension/01-fundamentals-and-formulas.md`.
