> 📁 Research base — [index](../README.md)

# Units, Axes, and Sign Conventions

> Verified on 2026-12-18 at https://create.roblox.com/docs/physics/units.md **[ROBLOX-DOC]**

## 1. Roblox ↔ SI Units (Official Table)
| Quantity | Roblox | SI | SI → Roblox Factor |
|---|---|---|---|
| Length | 1 stud | 0.28 m | ×3.5714 (m → stud) |
| Mass | 1 RMU (*Roblox Mass Unit*) | 21.952 kg | ×0.045554 (kg → RMU) |
| Time | 1 s | 1 s | ×1 |
| Density | 1 RMU/stud³ | 1,000 kg/m³ (water) | ×0.001 |
| Velocity | 3.57 stud/s | 1 m/s | ×3.5714 |
| Force | 0.163 Rowton (RMU·stud/s²) | 1 N | ×0.16269 |
| Torque | 0.581 Rowton·stud | 1 N·m | ×0.58105 |
| Spring stiffness | 0.0456 RMU/s² | 1 N/m | ×0.045554 |
| Damping | 0.0456 RMU/s | 1 N·s/m | ×0.045554 |
| Pressure | 1,290 RMU/(stud·s²) | 101,325 Pa | ×0.012731 |

Derived factors (checked via dimensional analysis: 1 RMU = 0.28³ m³ × 1,000 kg/m³ = 21.952 kg):
- **Acceleration:** ×3.5714 (m/s² → stud/s²). Thus, 9.81 m/s² = **35.0 stud/s²**.
- **Inertia:** kg·m² → RMU·stud² = ×1/(21.952·0.28²) = **×0.58105**.
- **Air density** at sea level: 0.00129 RMU/stud³ (= 1.29 kg/m³ per the official table; the ISA value at 15 °C is 1.225 kg/m³).

**Official `PhysicalProperties` limits:** density 0.0001–100 RMU/stud³; friction 0–2; elasticity 0–1.

## 2. The Gravity Problem (Mandatory Architecture Decision)
| Option | Gravity | Pros | Cons |
|---|---|---|---|
| **A. Roblox default** | `Workspace.Gravity = 196.2` stud/s² = **54.9 m/s² ≈ 5.6 g** | Default characters and jumps work as-is | With real masses, the car "weighs" 5.6× more in the solver: suspension sags out, tires computed at 9.81 are wrong |
| **B. Realistic gravity** | `Workspace.Gravity = 35` stud/s² | Coherent physics everywhere | Jumping, falling, and character animations need retuning (`JumpHeight`/`JumpPower`) |
| **C. Per-vehicle compensation** | World at 196.2; the car receives an upward force of $m(g_{\text{world}} - g_{\text{real}})$ | Realistic cars without disturbing characters | Loose world objects fall "too fast" near cars (ramps, cargo) |

**Recommendation [INFERENCE]:**
- **B** if the game is purely a driving game.
- **C** if the game includes on-foot combat and platforming in the style of GTA. In case C, the physics core computes everything in SI with $g = 9.81$ and adds the compensation force to the total force applied to the chassis.

> The original raw draft (omitted from repository, Part I §2.2) reaches a similar discussion. This table is the version verified against the official documentation.

## 3. Golden Rule: SI Core, Convert Only at the Boundary
```
[Roblox: studs, RMU, world Vector3]     →  Adapters/Units  →  [Core: m, kg, N, s, rad]
[Core: forces in N]                     →  Adapters/Units  →  [VectorForce.Force in Rowtons]
```
- **No** tire, suspension, or aero module knows about studs.
- All conversions live in a **single testable module** (`Core/Units`).
- Mass: read `AssemblyMass` (RMU) and convert, or define the "real" mass in configuration and tune part density/ballast to match (see `02-mass-weight-inertia/04-mass-in-roblox.md`).

## 4. Coordinate Axes
| System | X | Y | Z | Usage |
|---|---|---|---|---|
| **Roblox (CFrame)** | Right (`RightVector`) | Up (`UpVector`) | **Back** (`LookVector` = −Z) | World and parts |
| ISO 8855 (vehicle) | Forward | Left | Up | European textbooks, Pacejka (adapted) |
| SAE J670 | Forward | Right | Down | American textbooks (Milliken, Gillespie) |

**Convention used in this research base (inside the core):** wheel frame with
- $\hat e_x$ = wheel forward = `wheelCFrame.LookVector`
- $\hat e_y$ = **left** = `-wheelCFrame.RightVector`
- $\hat e_z$ = ground normal at contact (from `RaycastResult.Normal`), with $\hat e_x$ and $\hat e_y$ re-projected onto the ground plane

## 5. Slip Convention Used Throughout This Base
Let $V_x$, $V_y$ be the velocity of the contact point in the frame above, $\Omega$ the wheel spin rate (rad/s, positive rolling forward), and $R_e$ the effective rolling radius (m):

| Quantity | Definition | Unit |
|---|---|---|
| Rolling speed | $V_r = \Omega R_e$ | m/s |
| Longitudinal slip velocity | $V_{sx} = V_x - V_r$ | m/s |
| Lateral slip velocity | $V_{sy} = V_y$ | m/s |
| **Slip ratio** (Pacejka/ISO) | $\kappa = -V_{sx}/\lvert V_x\rvert = (V_r - V_x)/\lvert V_x\rvert$ | — |
| **Slip angle** | $\alpha = \arctan(-V_y/\lvert V_x\rvert)$ | rad |
| Force | $F_x > 0$ pushes forward; $F_y > 0$ pushes left | N |

Under this convention, $\kappa > 0$ means wheelspin (drive), $\kappa < 0$ means braking, and $\alpha > 0$ produces $F_y > 0$: the tire force always **opposes** the slip.

**Denominators:** $\lvert V_x\rvert$ goes to zero when the vehicle stops. Never divide by the raw value. Solutions are detailed in `04-tires/06-transient-and-low-speed.md`.
