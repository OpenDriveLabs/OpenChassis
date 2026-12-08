---
name: research-and-spec
description: Mandatory research-first workflow before writing any code. Prevents coding formulas or Roblox APIs from memory by requiring verified sources and a written specification in docs/specs/<module>.md prior to implementation.
---

# Research & Spec Before Code (No Coding From Memory)

Never write physics equations, vehicle behavior rules, or Roblox API integrations from memory. Every non-trivial subsystem or feature MUST have a written, source-backed specification under `docs/specs/<module>.md` before implementation begins.

## Mandatory Procedure

1. **Inspect Existing Code & Baseline**:
   - Read the relevant upstream A-Chassis 1.7.2 reference scripts in `packages/achassis/Scripts/` to understand existing rig hierarchy, naming, inputs, and behavior.
   - Read existing ADRs (`docs/adr/`) and `docs/physics/units-and-conventions.md`.
2. **Verify Primary Sources**:
   - Fetch or search official **Roblox Creator Documentation** for every Roblox API used (`Workspace:Spherecast`, `BasePart:ApplyImpulseAtPosition`, `CollectionService`, `InputAction`, `AudioPlayer`, `UnreliableRemoteEvent`, `workspace:BulkMoveTo`, etc.).
   - Verify vehicle dynamics equations (e.g., natural frequency spring-damper conversion, energy-capped damping, Pacejka Magic Formula, Kamm circle combined slip, Ackermann geometry) against established literature before writing math.
3. **Author `docs/specs/<module>.md`**:
   - Copy `docs/specs/0000-template.md`.
   - Record exact sources, exact SI formulas, coordinate conventions (`-Z` forward, `+X` right, `+Y` up), edge cases (0 km/h rest, slopes, 20/60/240 FPS), and concrete Studio drive test maneuvers.
4. **Implement & Verify Against the Spec**:
   - Implement strictly to the documented equations and edge-case guards.
   - Run the Lune unit/invariance suite AND the mandatory Roblox Studio drive test (`studio-playtest-mcp`) before marking the task done.
