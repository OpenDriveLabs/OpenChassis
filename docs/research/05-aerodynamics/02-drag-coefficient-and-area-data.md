> 📁 Research base — [index](../README.md) · Aerodynamics

# 2. Real-World $C_D$ and Drag Area Data

## 2.1 $C_D$ by vehicle [PRESS/manufacturer — published figures; measurements across different wind tunnels are not strictly comparable]
| Vehicle | $C_D$ |
|---|---|
| Mercedes EQS | 0.20 |
| Tesla Model S (2021) | 0.208 |
| Tesla Model 3 | 0.23 |
| Chevrolet Corvette C6 | 0.286 |
| Ford Crown Victoria | 0.33 |
| Mazda Miata (NA) | 0.38 |
| Lamborghini Countach | 0.42 |
| Jeep Wrangler JL | 0.454 |
| Mercedes G-Class | 0.54 |
| Hummer H2 | 0.57 |

General ranges: modern passenger car **0.25–0.30**; SUV **0.35–0.45**.

## 2.2 Drag area $C_D A$ (the number that matters)
| Vehicle | $C_D A$ (ft²) | $C_D A$ (m²) |
|---|---|---|
| Honda Insight (1st generation) | 5.1 | 0.47 |
| Average full-size car | ~8 | ~0.74 |
| Hummer H2 | 26.5 | 2.46 |

- Estimated frontal area: $A \approx 0.80$–$0.85 \times$ width × height **[TEXTBOOK: common approximation, Wong/Hucho]**.
- **Design takeaway:** the H2 has **5×** the drag area of the Insight. In a game, that means SUVs/vans/trucks should be **aerodynamically drag-limited** on top speed and lose speed noticeably when coasting off-throttle.

## 2.3 Suggested $C_D$, $A$, and $C_L$ by GTA-like archetype [INFERENCE from the tables above + Hucho, qualitative]
| Archetype | $C_D$ | $A$ (m²) | $C_{L,f}$ | $C_{L,r}$ | Notes |
|---|---|---|---|---|---|
| Sedan | 0.30 | 2.2 | +0.05 | +0.10 | Mild lift: feels "light" at 200 km/h |
| Classic muscle car | 0.45 | 2.1 | +0.15 | +0.15 | Unstable at high speed: good for vehicle character |
| Modern supercar | 0.33 | 1.9 | −0.15 | −0.25 | Moderate downforce |
| Winged track car | 0.45–0.55 | 1.8 | −0.8 | −1.2 | See [03-downforce-and-ground-effect.md](03-downforce-and-ground-effect.md) |
| SUV | 0.40 | 2.8 | +0.10 | +0.10 | |
| Van / light truck | 0.45–0.55 | 3.5–4.5 | +0.05 | +0.05 | |
| Motorcycle + rider | 0.6–0.7 | 0.6–0.7 | ~0 | ~0 | $C_DA$ ≈ 0.35–0.45 [INFERENCE] |
