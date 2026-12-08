# ADR-0003: Simplified Pacejka Tire Model & Wheel Rotational Dynamics

- **Status:** Accepted
- **Date:** 2026-12-07
- **Deciders:** OpenDriveLabs

## Context
Simcade realism (Forza / Gran Turismo feel) requires progressive grip buildup, predictable breakaway past peak slip, realistic trade-offs between braking and cornering, and genuine ABS/TCS/ESC behavior rather than scripted velocity caps.

## Decision
1. **Simplified Pacejka Magic Formula (`B, C, D, E`):** Compute longitudinal and lateral normalized grip curves from slip ratio and slip angle.
2. **Combined Slip (Friction Ellipse / Kamm Circle):** Couple longitudinal and lateral forces so heavy braking/throttle consumes lateral cornering grip naturally.
3. **Tire Load Sensitivity:** Scale peak friction coefficient nonlinearly with normal load `Fz` so weight transfer and Anti-Roll Bars genuinely alter understeer/oversteer balance.
4. **Dynamic Camber Interaction:** Feed suspension camber angle into lateral grip and optimal slip response.
5. **Low-Speed Transition (0–10 km/h):** Blend smoothly into a velocity-clamped static/viscous friction regime near rest so vehicles remain stable on slopes without division-by-zero slip oscillations.
6. **Surface & Compound System:** Map `Shapecast` `Enum.Material` hits (asphalt, dirt, grass, sand, ice) plus a `Wetness` attribute against compound presets (`Street`, `Sport`, `Semi-Slick`, `Slick`, `Drift`, `Off-Road`).
7. **Real Wheel Rotational Inertia (`ω`):** Integrate per-wheel angular velocity inside the fixed-timestep loop from drive torque, brake torque, and tire ground reaction force — enabling authentic wheelspin, lockups, ABS pulsing, and TCS intervention.

## Consequences
### Positive
- Genuine, predictable drift/counter-steer behavior and physically accurate ABS/TCS/ESC.
- Compound and surface changes feel immediately distinct without per-car hacks.

### Negative / Trade-offs
- Requires careful low-speed damping validation in Lune tests to guarantee zero hill-creep jitter.

### Compliance & Verification
- Covered by unit tests in `packages/physics/tests/` for Pacejka peak/falloff, Kamm ellipse saturation, load sensitivity, and zero-speed hill hold.
