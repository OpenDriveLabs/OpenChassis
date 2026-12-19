> 📁 Research base — [index](../README.md) · Roblox engine

# 4. Applying Forces and Reading Contact (the World Adapter)

## 4.1 How to apply vehicle forces
**Recommended option:** one `VectorForce` (`RelativeTo = World`, `ApplyAtCenterOfMass = true`) + one `Torque` (`RelativeTo = World`) on the root part, updated **once per step** inside simulation.
- Net force: $\vec F = \sum_i \vec F_i$ (tires + suspension + aero + gravity compensation).
- Net torque about the CG: $\vec T = \sum_i (\vec p_i - \vec c)\times\vec F_i$, where $\vec p_i$ is the point of application.
- Compute everything in **SI** and convert **at the boundary**: force ×0.16269 (N → Rowton); torque ×0.58105 (N·m → Rowton·stud) ([00-methodology/units-and-conventions.md](../00-methodology/units-and-conventions.md)).
- **Why not `ApplyImpulse`?** It also has simulation access. Impulses apply instantaneously in a single step, whereas `VectorForce` distributes across the frame's ~4 *worldsteps*, producing smoother motion. Equivalence: impulse = $\vec F\,\Delta t$ **[INFERENCE]**.
- **Do not** create 4 separate `VectorForce` instances (one per wheel) with `ApplyAtCenterOfMass = false`: the physical result is identical, with 4× more instances and extra predicted properties.

## 4.2 Lateral force application height (gameplay tuning trick)
| Height | Effect |
|---|---|
| Ground contact patch (physical) | Realistic body roll; with a high CG, realistic rollover |
| Wheel center | Reduced body roll |
| Roll center height | Geometrically controlled roll ([02-mass-weight-inertia/02-load-transfer.md](../02-mass-weight-inertia/02-load-transfer.md) §2.3) |

**[GAME MODEL]:** a parameter `forceApplicationHeight` ∈ [0, 1] interpolating between the contact patch and the CG lets you tune rollover tendency per car without altering tire physics.

## 4.3 Wheel contact
- `Spherecast` (Safe, simulation access): origin = top of suspension travel, radius = tire radius, direction = −suspension axis × (travel + margin).
- `RaycastParams`: `FilterType = Exclude` containing the vehicle itself and characters; `IgnoreWater = false` if you want to detect Terrain water; dedicated `CollisionGroup`.
- `RaycastResult`: `Position`, `Normal`, `Material`, `Instance`, `Distance`.
- **Moving platforms:** ground velocity at contact = `hit.Instance:GetVelocityAtPosition(p)` (simulation access ✓, Safe). Subtract this from the vehicle's contact velocity (cars on flatbeds, ferries, elevators).

## 4.4 Reading chassis state (once per step)
```
cf   = root.CFrame                    (stud)
v    = root.AssemblyLinearVelocity    (stud/s)  → ÷3.5714 = m/s
w    = root.AssemblyAngularVelocity   (rad/s)   → no conversion
com  = root.AssemblyCenterOfMass      (stud)
mass = root.AssemblyMass              (RMU)     → ×21.952 = kg
```
Velocity at a point: $\vec v_p = \vec v + \vec\omega\times(\vec p - \vec c)$, in SI after converting $\vec v$ and $(\vec p - \vec c)$.
