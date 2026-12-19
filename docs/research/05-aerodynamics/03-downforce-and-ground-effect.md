> 📁 Research base — [index](../README.md) · Aerodynamics

# 3. Downforce: Wings, Diffuser, Ground Effect, and Aero Balance

## 3.1 Components and what they do [TEXTBOOK: Katz, *Race Car Aerodynamics*; Hucho]
| Component | Mechanism | Typical effect |
|---|---|---|
| **Spoiler** (trunk lip) | "Cuts" airflow and raises pressure over the rear deck | Reduces rear lift; little extra drag |
| **Rear wing** | Inverted airfoil: high pressure on top, low pressure underneath | Large rear downforce, with drag penalty |
| **Front splitter** | Flat plane that captures high frontal stagnation pressure | Front downforce |
| **Flat floor + diffuser** | Accelerates air under the car (Venturi) → low pressure | Efficient downforce (low drag), **sensitive to ride height** |
| **Skirts / ground effect** | Seal the sides of the underbody | Multiplies underbody downforce |

## 3.2 Order of magnitude (calculated in this research)
Track car with $C_L$ = −3.0, $A$ = 1.9 m², 1,250 kg, at 250 km/h: downforce = ½ · 1.225 · 3.0 · 1.9 · 69.4² = **16.8 kN ≈ 1.37× its weight**. That is prototype/formula-car territory; GT cars are well below this **[INFERENCE on order of magnitude]**.
> The popular claim that "an F1 car could drive upside down" depends on speed and configuration: **[UNVERIFIED]** as a tested fact.

## 3.3 Aerodynamic balance (what changes high-speed handling)
$$\text{balance}_{f} = \frac{C_{L,f}}{C_L}$$
- Aero balance **ahead of** the static weight distribution → the car **oversteers at high speed** (dangerous).
- **Behind** → stable, understeers at high speed. Road cars are engineered this way.
- **Under braking**, the car dives: the front drops and the diffuser/splitter gain downforce. This shifting balance is *pitch sensitivity*.

## 3.4 Ride height sensitivity
For a flat floor/diffuser, downforce grows as the car lowers until airflow "chokes" (*stall*) and collapses sharply, which causes *porpoising* **[TEXTBOOK: Katz, qualitative]**.

**Game model [GAME MODEL]:**
$$C_{L,floor}(h) = C_{L0}\cdot g\!\left(\frac{h}{h_{ref}}\right),\qquad g(x) = \begin{cases}x^{-0.5} & x > x_{stall}\\ \text{linear drop to }0.5\,g(x_{stall}) & x \le x_{stall}\end{cases}$$
The ride height $h$ at each axle comes from suspension travel (already computed).

## 3.5 Downforce × tire (why grip "increases" at high speed)
Downforce adds to tire normal load $F_z$. Because of load sensitivity, grip increases **less** than load: doubling the load yields only 1.66× peak lateral force on the reference tire ([04-tires/05-load-pressure-camber-temperature.md](../04-tires/05-load-pressure-camber-temperature.md) §5.1).
It also compresses the springs: a high-downforce car **needs** stiff springs, otherwise it bottoms out (and loses downforce per §3.4).

## 3.6 Active wings / DRS / airbrake [GAME MODEL]
Implement as state-dependent $C_L$ and $C_D$ (wing deployment/angle 0–1). Airbrake: when braking above X km/h, $C_D$ +0.3 and $C_{L,r}$ −0.3. Real supercars and hypercars use active aero like this, and it gives a car a distinct "signature."
