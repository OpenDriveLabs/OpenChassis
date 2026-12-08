---
name: studio-playtest-mcp
description: Umbilical-first Studio Proving Ground & Virtual Driver verification workflow (`umbilical test --hidden` in 1 call), reserving Roblox Studio MCP (`screen_capture`) for final phase visual checks to save token/MCP quota.
---

# Studio Proving Ground & Virtual Driver (`Umbilical-First`)

## Absolute Done Gate
**NEVER declare any vehicle, physics, or runtime task "done" or "working" until it has been verified by real driving maneuvers in Roblox Studio.**
- **Default (Zero MCP Quota):** Run the entire Virtual Driver Proving Ground suite in **one** `umbilical test --hidden` invocation.
- **Phase Milestone Closeout:** Optionally perform one `Roblox_Studio:screen_capture` in Play mode to visually verify rig/suspension geometry.
- **Git + Umbilical** is the single source of truth. Never treat Studio-only edits as canonical.

## Standard Workflow (1-Command Verification)

1. **Run Static & Lune Quality Gate:**
   ```powershell
   .\scripts\check.ps1
   ```
2. **Run Full Virtual Driver Proving Ground (`umbilical test --hidden`):**
   ```powershell
   umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","RestStability","StraightAcceleration","StepSteerLeftRight","BrakeAndReverse","SuspensionDrop","ProfilerSanity"]}' --json
   ```
   Assert:
   - `ok == true` and `value.passed == true` (`STUDIO exit=0`).
   - `RestStability`: `distanceMeters < 0.5`, `minUpY > 0.98`.
   - `StraightAcceleration`: `peakSpeedKmh > 40`, `distanceMeters > 15`, `minUpY > 0.95`.
   - `StepSteerLeftRight`: `left.yawDeltaDeg < -10`, `right.yawDeltaDeg > 10`, `peakLatG > 0.15`.
   - `BrakeAndReverse`: `accel.peakSpeedKmh > 25`, `brakeReverse.minForwardSpeedKmh < -8`.
   - `SuspensionDrop`: `minUpY > 0.95`, `finalVerticalVelMs < 0.5`.
   - `ProfilerSanity`: within `Profiler.DEFAULT_BUDGETS` (`violations == {}`).
3. **Optional Visual Capture (Phase Closeout / Visual Debugging Only):**
   - Only when closing a phase or debugging geometry/rendering, start `umbilical serve apps/demo-place/default.project.json --no-tray`, wait via `umbilical status --wait`, enter Play mode (`start_stop_play`), capture `screen_capture`, check `umbilical logs --level error,warning`, and stop Play mode cleanly.
