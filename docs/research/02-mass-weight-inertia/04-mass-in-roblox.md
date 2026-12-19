> 📁 Research base — [index](../README.md) · Mass and weight

# 4. Mass, CG, and Inertia in Roblox (Making the Car "Weigh" Right)

> Verified on 2026-12-18 against the `BasePart`, `PhysicalProperties`, and `units` Creator Hub pages **[ROBLOX-DOC]**.

## 4.1 How Roblox Computes Mass and Inertia
- `BasePart.Mass` = **volume × density** (read-only). Volume comes from `Size` + `Shape`, and density comes from `Material` or `CustomPhysicalProperties`.
- `AssemblyMass` = sum of masses of all rigidly connected parts (welds, `WeldConstraint`, *rigid joints*), excluding `Massless` parts.
- `AssemblyCenterOfMass` = assembly CG (in world space). `BasePart.CenterOfMass` = part local CG.
- **There is no API to set the inertia tensor.** The engine computes it from part geometry and mass. Searching the `BasePart` member list found no `*Inertia*` property **[ROBLOX-DOC, verified]**.
- `Massless = true`: the part contributes zero mass **when it is not the root** of the assembly.

## 4.2 Units (Key Reminders)
- 1 RMU = 21.952 kg → a **1,500 kg car = 68.33 RMU**.
- Density in RMU/stud³; limits 0.0001 to 100.
- Inertia: kg·m² × 0.58105 = RMU·stud².

## 4.3 Recipe: "Physics Chassis" + Ballast + Massless Visuals [GAME-MODEL, recommended pattern]
```
Car (Model)
├─ Body (Part, root)            ← physics box: CanCollide, low density, defines collision
├─ Ballast_Center (Part)        ← invisible ballast: CanCollide=false, CanQuery=false, high density, at desired CG height
├─ Ballast_Front / _Rear (Part) ← end ballasts: tune F/R distribution and YAW INERTIA
├─ Visual (Model)               ← MeshParts with Massless=true, CanCollide=false, welded to Body
└─ Wheels (Model)               ← visual only (raycast): Massless=true, no collision
```
1. **Total mass:** split the 68.33 RMU between `Body` and the ballasts.
2. **CG:** position the ballasts so `AssemblyCenterOfMass` sits at $h$ ≈ 0.55 m (1.96 stud) off the ground and at the right $a$/$b$ from the axles. Verify by reading the property.
3. **Yaw inertia:** with total mass fixed, inertia increases when you **move** the ballasts away from the CG. Two equal ballasts of mass $m_b$ at $\pm d$ from the CG add $2m_b d^2$. Adjust $d$ until the measured $I_{zz}$ (see 4.4) ≈ $DI\cdot m\,a\,b$.
4. **Massless wheels:** on a raycast car the wheel is a **mathematical state** (Ω, deflection), not a physical part. Wheel inertia lives in code (`04-tires/02-kinematics-and-slip.md` §2.5).

## 4.4 How to Measure the Inertia Roblox Computed
With no API, measure by dynamic response: apply a known torque $T$ (via `Torque` or `ApplyAngularImpulse`) to the car airborne in zero gravity during a Studio test, and measure $\dot\omega$:
$$I_{zz} = T/\dot\omega\qquad(\text{or } I = J/\Delta\omega \text{ with angular impulse } J)$$
For a single box part, the analytical formula is $I_{zz} = \frac{m}{12}(w^2 + l^2)$ **[TEXTBOOK]**. Use it to estimate before measuring.

## 4.5 Gravity and Weight in Roblox
- Default gravity: 196.2 stud/s² (≈ 5.6 real g). With real mass, the solver **weight** becomes 5.6× too large.
- Option C from `00-methodology/units-and-conventions.md` (world at 196.2, "real" car): apply the upward compensation force:
$$F_{comp} = m_{RMU}(g_{\text{world}} - g_{\text{real}}) = 68.33 \cdot (196.2 - 35.0) = \mathbf{11,015\text{ Rowton}}$$
  at the CG every step, summed into the car's total forces. **Remember** to use $g_{\text{real}}$ for static weight, spring *preload*, and related calculations.
- **With server authority**, `Workspace.Gravity` is read in the solver. Read it once and pass it to the core as configuration — never hardcode it.

## 4.6 Known Issues and Fixes
| Issue | Cause | Fix |
|---|---|---|
| Car "floats" or fails to sag the suspension | Low total mass (plastic parts: density 0.7) with springs sized for 1,500 kg | Compute springs from converted `AssemblyMass`, or adjust part mass to match config |
| Car rolls over easily | High CG (MeshPart body has mass) | `Massless` on visuals; low ballast |
| Spins like a top | Low inertia (mass concentrated at center) | End ballasts (4.3 step 3) |
| Collision with another car launches it flying | Extreme mass ratio or ultra-light car | Real masses on both; respect ballast density cap (max 100) |
| Instability when welding many parts | High mass ratio between welded parts | Rarely an issue with rigid welds (they form one assembly); avoid *non-rigid* constraints with mass ratio > 1:50 **[INFERENCE]** |
| Mass shifts when swapping body material | Density comes from `Material` | Fixed `CustomPhysicalProperties` on `Body` and ballasts |
