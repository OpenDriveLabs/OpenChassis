> 📁 Research base — [index](../README.md) · Aerodynamics

# 5. Aerodynamics in Roblox: Native Forces vs. Custom Model

> Verified on 2026-12-18 **[ROBLOX-DOC]**: `Workspace.FluidForces`, `Workspace.AirDensity`, `Workspace.GlobalWind`, `Workspace.AirTurbulenceIntensity`, `BasePart.EnableFluidForces`, enum `FluidFidelity`.

## 5.1 What the engine provides
| Feature | What it is | Notes |
|---|---|---|
| `Workspace.FluidForces` | Enum that toggles engine aerodynamic forces (`Experimental` enables; `Default` disables) | **Cannot be changed by script** (Studio only) |
| `BasePart.EnableFluidForces` | Per-part toggle; default `true` | Disable on car parts when using a custom model |
| `Workspace.AirDensity` | RMU/stud³; sea level = 0.00129 | Decays with Y |
| `Workspace.AirTurbulenceIntensity` | 0–1 | Wind noise |
| `Workspace.GlobalWind` | Vector3 | Simulation access ✓ |
| `FluidFidelity` | Geometry fidelity for fluid simulation (includes `UseCollisionGeometry`) | Affects cost and accuracy |

## 5.2 Why use a custom model for cars [INFERENCE]
| Criterion | Native forces | Custom model (`Aero` in core) |
|---|---|---|
| Per-car $C_D$/$C_L$ control | Indirect (mesh shape) | Direct (values from table in [02-drag-coefficient-and-area-data.md](02-drag-coefficient-and-area-data.md)) |
| Per-axle downforce, ground effect, slipstream | No | Yes |
| Determinism for prediction/rollback | Unknown | Full (pure function) |
| Cost | Depends on geometry | Negligible |
| Shape realism | Better for arbitrary objects (debris, parachutes) | Only what you model |

**Recommendation:** use native forces for **loose objects** (debris, light aircraft if desired) and a **custom model for vehicles**, with `EnableFluidForces = false` on all vehicle parts so drag is not double-counted.

## 5.3 `Aero` module (contract)
Inputs: chassis velocity in m/s (vehicle frame), wind (m/s), $\rho$, axle ride heights, slipstream factor.
Outputs: force in N and application point per axle (front/rear) + lateral force + yawing moment.
Code in [10-luau-architecture/04-reference-code.md](../10-luau-architecture/04-reference-code.md).

## 5.4 Pitfalls
- **Units:** Roblox $\rho$ in RMU/stud³ and velocity in stud/s yield force in Rowton. That works internally, **but** mixing them with $C_D A$ in m² introduces a 3.57² = 12.8× error. Keep everything in SI inside the core.
- **Air velocity:** use the **CG** velocity; during rapid yaw (drifting), real lateral drag is large. Approximate it with a lateral force $q\,C_{S}A_{side}$, where $A_{side} \approx$ 2–3× $A$.
- **Upside-down / airborne car:** should you disable downforce if the wheels leave the ground for > 0.2 s? **No**: real airflow still acts on wings/body, while ground effect ([03-downforce-and-ground-effect.md](03-downforce-and-ground-effect.md) §3.4) naturally fades away from the ground. Use a large $h$ → small $g(x)$.
