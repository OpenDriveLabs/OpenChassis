# ADR-0002: Shapecast Suspension & FPS-Invariant Simulation

- **Status:** Accepted
- **Date:** 2026-12-07
- **Deciders:** OpenDriveLabs

## Context
Two major failure modes plague Roblox vehicle systems:
1. Native `SpringConstraint` + physical wheel rigs jitter and fight the internal physics solver at high speeds.
2. Naive raycast + `VectorForce` suspensions run once per client frame while Roblox's solver steps at 240 Hz (or adaptive 60/120/240 Hz). At 20–30 FPS, large `dt` values cause spring overshooting, bouncing, and framerate-dependent acceleration/top speed.

## Decision
1. **Shapecast Contact + Impulse Solver:** Use `Spherecast` / `Blockcast` ground detection paired with `ApplyImpulseAtPosition` so tire normal forces (`Fz`) are clean, noise-free, and immune to constraint jitter.
2. **Axle-Oriented Architecture:** Model suspension around N independent `Axles` (targeting 4-wheel vehicles in V1 while naturally supporting 4WS and future 6x6/solid-axle expansion).
3. **Simcade Dynamics (V1):**
   - Asymmetric **Bump / Rebound** damping
   - Progressive springs + soft **Bump Stops**
   - Per-axle **Anti-Roll Bars (ARB)** transferring load left <-> right
   - Dynamic geometry: **Camber gain**, **Ackermann steering**, and **Anti-Dive / Anti-Squat**
4. **Mass-Auto-Calibrated Tuning:** Primary tuning via **Natural Frequency (`Hz`)** and **Damping Ratios (`BumpRatio`, `ReboundRatio`)** auto-calibrated against real vehicle corner mass, with optional manual SI (`N/m`, `N·s/m`) overrides.
5. **FPS Invariance:**
   - Fixed-timestep accumulator (`1/60s` or `1/120s`) with clamped `dt` for powertrain, tire rotation, and assists.
   - Analytically energy-capped suspension impulse calculations so low framerates (20 FPS) cannot inject excessive spring energy.
   - `PreRender` visual wheel interpolation smooth up to 240 Hz.

## Consequences
### Positive
- Identical 0–100 km/h, braking, and landing stability across 20, 60, and 240 FPS.
- Swapping vehicle body weight no longer breaks suspension ride height or bounce.

### Negative / Trade-offs
- Requires a dedicated multi-FPS invariance test harness in Lune to guard against regressions.

### Compliance & Verification
- Verified via automated Lune multi-FPS (20 / 60 / 240 FPS) test assertions in `packages/physics/tests/`.
- Verified in Studio via `PhysicsSteppingMethod` runtime health checks and MCP telemetry playtests.
