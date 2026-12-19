> 📁 Research base — [index](../README.md) · Roblox engine

# 2. Vehicle APIs: Simulation Access and Thread Safety

> Verified on 2026-12-18 on each class reference page **[ROBLOX-DOC]**. "Yes ✓" = safe to use inside `BindToSimulation`.

| API | Simulation Access | Thread safety | Role in vehicle |
|---|---|---|---|
| `BasePart.CFrame` | Yes ✓ | ReadSafe | Chassis pose |
| `BasePart.AssemblyLinearVelocity` | Yes ✓ | ReadSafe | CG velocity |
| `BasePart.AssemblyAngularVelocity` | Yes ✓ | ReadSafe | Yaw/roll rates |
| `BasePart.AssemblyCenterOfMass` | Yes ✓ | ReadSafe | Moment arm for torques |
| `BasePart.AssemblyMass` | Yes ✓ | ReadSafe | Mass (RMU) |
| `BasePart.CenterOfMass` | Yes ✓ | ReadSafe | Local CG |
| `BasePart.CustomPhysicalProperties` | Yes ✓ | ReadSafe | — |
| `BasePart.Massless` | Yes ✓ | ReadSafe | — |
| `BasePart.RootPriority` | **No** | ReadSafe | Configure beforehand |
| `BasePart:ApplyImpulse` / `ApplyImpulseAtPosition` / `ApplyAngularImpulse` | Yes ✓ | **Unsafe** | Alternative to `VectorForce` |
| `BasePart:GetVelocityAtPosition` | Yes ✓ | Safe | Velocity at contact patch |
| `BasePart:GetRenderCFrame` | **No** | Unsafe | Visuals only |
| `VectorForce.Force`, `.RelativeTo`, `.ApplyAtCenterOfMass` | Yes ✓ | ReadSafe | **Apply net force** |
| `Torque.Torque`, `.RelativeTo` | Yes ✓ | — | **Apply net torque** |
| `WorldRoot:Raycast` | Yes ✓ | **Safe** | Simple contact |
| `WorldRoot:Spherecast(position, radius, direction, params?)` | Yes ✓ | **Safe** | **Recommended contact cast** |
| `WorldRoot:Shapecast(part, direction, params?, cframeOverride?, sizeOverride?)` | Yes ✓ | **Unsafe** | Cylinder contact; does not detect initial overlap |
| `Workspace.GlobalWind` | Yes ✓ | ReadSafe | Wind |
| `InputAction:GetState()` | Yes ✓ | Safe | Player input (all players, client and server) |
| Attributes (`SetAttribute`/`GetAttribute`) on **predicted** instances | Yes (write **only** inside simulation) | — | **Vehicle state** ($\Omega$, deflections, gear) |
| `Instance:Destroy()`, changing `Parent` | **No** (error) | — | Flag intent and destroy outside simulation |

**Replicated attribute limits:** only the **first 64** attributes on an instance are replicated, attribute name ≤ 50 chars, string value ≤ 50 chars. Therefore, store each wheel's state **on the wheel's `Attachment`** (each instance gets its own 64), rather than dumping everything onto the chassis.

**Rule of thumb:** if an API is not listed in this table, check its *Simulation Access* badge on its reference page before using it in the core.
