---
name: bug-hunter
description: Autonomously hunt numerical instabilities, frame-rate coupling, memory allocations, architecture violations, and edge-case regressions across OpenChassis before any manual Studio test.
---

# Autonomous Bug Hunter

Run this workflow proactively after physics/core changes or when diagnosing subtle driving bugs so the maintainer only spends manual Studio time on final *game feel*.

## Steps
1. Run the automated hunter script:
   ```powershell
   .\scripts\bug-hunt.ps1
   ```
2. Inspect the current `git diff` for high-risk vehicle-physics failure modes:
   - **Numerical safety:** unguarded division by zero, `sqrt` of negative numbers, missing `NaN`/`Inf` clamps, unbounded damping or tire impulses near `0 km/h`.
   - **Frame-rate coupling:** any force, damping, ABS recovery, or tire slip term dependent on raw `dt` without fixed-timestep or exponential integration (`1 - exp(-rate * dt)`).
   - **Pure physics isolation:** `game`, `workspace`, `Instance`, `script`, or `GetService` accidentally referenced inside `packages/physics/src`.
   - **Hot-path allocations:** table literals `{}` or `setmetatable` created inside per-corner, per-substep loops.
   - **Contract regressions:** broken `Vehicle` tag + `TuneId` contract, scripts placed inside vehicle models, or plugins bypassing `PluginContext`.
3. Reproduce every suspected bug as a deterministic headless test case inside `packages/physics/tests/BugHunterTests.luau` before fixing it.
4. Fix the root cause cleanly (never loosen assertions or silence warnings).
5. Re-run `.\scripts\check.ps1` and `.\scripts\bug-hunt.ps1` until both exit `0` with zero warnings.
6. Only if runtime geometry, contact hulls, or Studio rendering are affected, follow up with `.\scripts\drivebench.ps1 -Quick`.
