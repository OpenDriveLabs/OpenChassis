> 📁 Research base — [index](../README.md) · Roblox engine

# 5. Known Roblox Vehicle Issues and Fixes

| # | Symptom | Likely cause | Fix | Where |
|---|---|---|---|---|
| 1 | Car jitters / creeps while parked | Slip dividing by $V \approx 0$ | Deflection-based relaxation + low-speed damping | [04-tires/06](../04-tires/06-transient-and-low-speed.md) |
| 2 | Different physics at 30 vs. 144 FPS | Forces computed per frame with variable `dt` | `BindToSimulation` at 60 Hz or fixed accumulator | [01](01-solver-timestep-and-fixed-simulation.md) |
| 3 | Blows up under hard braking / low FPS | Wheel spin ($\Omega$) integrated with too large a step | 4–8× substeps and brake-torque clamp | [04-tires/02](../04-tires/02-kinematics-and-slip.md) §2.5 |
| 4 | Car "feels" wrong weight, sagged suspension | Gravity 196.2 × real mass | Gravity 35 **or** compensation force | [02-mass-weight-inertia/04](../02-mass-weight-inertia/04-mass-in-roblox.md) §4.5 |
| 5 | Forces off by 12.8× | Mixing studs and meters ($3.57^2$) | 100% SI core; unit conversion in one adapter module | [00-methodology/units-and-conventions.md](../00-methodology/units-and-conventions.md) |
| 6 | "Infinite" cornering grip while accelerating | Separate clamps on $F_x$ and $F_y$ | Combined slip | [04-tires/04](../04-tires/04-combined-slip.md) |
| 7 | Rolls over on every turn | High CG (visual parts have mass) / contact-patch force with stiff suspension | `Massless` on visuals; tuned application height | [02-mass-weight-inertia/04](../02-mass-weight-inertia/04-mass-in-roblox.md), [04](04-applying-forces-and-contact.md) §4.2 |
| 8 | Wheel "drops into" curb and launches car | Single ray; step jump in contact height | `Spherecast` + tire as series spring + bump stop | [04-tires/08](../04-tires/08-contact-deformation-damage.md) |
| 9 | Bounces on mesh seams | Abrupt jump in mesh normal | Normal smoothing; `Spherecast` rounds edges | [04-tires/08](../04-tires/08-contact-deformation-damage.md) |
| 10 | Tunnels through walls at high speed | *Tunneling*: limited CCD | Coarse chassis collider (no thin parts); physical drag-limited top speed; forward raycast for impacts >300 km/h [INFERENCE] | — |
| 11 | Car snaps/rubber-bands after rollback (server authority) | Unsynchronized state in Lua table | Store state in attributes on predicted instances | [03](03-networking-authority-and-replication.md) §3.3 |
| 12 | Error inside `BindToSimulation` | Accessing API without simulation access (e.g., `Destroy`, `Sound`, `Bones`) | Write attribute + apply in `RenderStepped` | [02](02-simulation-apis-and-thread-safety.md) |
| 13 | Visual wheels jitter | Reading visuals directly inside simulation without interpolation | Update visuals in `RenderStepped` from rendered chassis `CFrame` + attributes | [10-luau-architecture/01](../10-luau-architecture/01-folder-structure.md) |
| 14 | Car falls asleep and ignores input | Resting assembly (*sleep*) with zero force | Any nonzero force wakes it; apply a minimal impulse when receiving input [INFERENCE] | — |
| 15 | Lag spikes on owner handoff (model B) | Automatic `SetNetworkOwner` thrashing | Lock owner on seat entry; server owns when unoccupied | [03](03-networking-authority-and-replication.md) §3.4 |
| 16 | Physical wheel constraints (`Cylindrical`/`Hinge`) unstable at high speed | Physical wheels with high mass ratio and angular velocity | **Raycast/spherecast** wheels (mathematical state), the standard of this research base | [03-suspension/03](../03-suspension/03-simulation-by-type.md) |
