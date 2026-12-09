# Spec: [Module or Feature Name]

- **Target Version:** `vX.Y.Z`
- **Status:** Draft | Approved | Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
State the single focused deliverable for this spec and explicitly list what is out of scope for this version.

## 2. References & Sources (No Coding From Memory)
List every primary source actually consulted before writing code:
- **Vehicle Dynamics / Math Literature:** (exact paper, textbook, or verified equation source)
- **Official Roblox Creator Docs / API Reference:** (exact APIs, signatures, coordinate frames, units)
- **Upstream A-Chassis 1.7.2 Baseline (`packages/achassis/Scripts/`):** (exact files and lines inspected)

## 3. Mathematical Model & Exact Formulas (SI)
Define all inputs, outputs, constants, SI units (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`, `s`), and exact equations, including clamping/stability guards.

## 4. Expected Behavior & Edge Cases
- **0 km/h / Rest State:** (what prevents drift, jitter, or division by zero)
- **Slopes & Uneven Ground:** (expected reaction)
- **Multi-FPS Bounds (20 / 60 / 240 FPS):** (invariance expectations and energy caps)
- **Invalid / Missing Configs or Attributes:** (explicit fail-safe or assertion behavior)

## 5. Verification Plan
1. **Static & Lune Unit Tests:** (exact formulas and 20/60/240 FPS assertions to run in `lune`)
2. **DriveBench (`.\scripts\drivebench.ps1`, headless):**
   - Existing scenarios that must stay green, plus any new maneuver or check this spec adds
     (register it in `scripts/drivebench.ps1`)
   - Expected telemetry thresholds for the new behavior (speed, forces, positions, zero errors)
   - Optional visual capture (Studio MCP `screen_capture`) only for geometry or rendering changes
