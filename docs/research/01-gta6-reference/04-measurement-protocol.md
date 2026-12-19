> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Protocol for Measuring GTA 6 Suspension Directly In-Game

Without access to the game files, the only honest way to obtain "GTA 6 data" is to **measure it in-game**. Reproducible protocol:

1. **Capture:** record at 60 fps (or 120 fps if the console allows) with a fixed side camera (cinematic / photo mode), car parked on flat ground.
2. **Ride frequency:** drop the car off a small ledge or jump on the hood/trunk and count frames between body oscillation peaks: $f = \text{fps}/N_{\text{frames}}$.
3. **Damping (logarithmic decrement):** measure the amplitude of two successive peaks $x_1, x_2$: $\delta = \ln(x_1/x_2)$ and $\zeta = \delta/\sqrt{4\pi^2 + \delta^2}$. (E.g., $x_2/x_1 = 0.2$ → $\delta = 1.61$ → $\zeta \approx 0.25$.)
4. **Roll gradient:** drive a constant-radius circle (measured on the map) at constant speed (speedometer); $a_y = v^2/r$. Measure the roll angle from a rear-on frame: gradient = $\phi/(a_y/g)$ in °/g. Compare against OptimumG (1.0–1.8 °/g for sedans).
5. **Pitch:** full braking from 100 km/h; dive angle ÷ deceleration (in g).
6. **Kit effect:** repeat steps 2–5 with Stock, Lowered, and Raised on the same car and tabulate alongside the stat bars (asphalt/off-road).
7. **Air Bag / hydraulics:** measure the height difference parked vs. driving and the raise/drop time (equivalent pump/compressor flow rate).

Repeat this across 5–6 archetypes (Ganado muscle, Growler sports, FWD minivan, Bison pickup, Bison Monster, Sanchez dirt bike) and you will have the **first public table of measured effective GTA 6 suspension parameters** to feed into `VehicleConfig`.
