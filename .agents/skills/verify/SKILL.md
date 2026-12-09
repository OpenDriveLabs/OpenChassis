---
name: verify
description: Verify an OpenChassis change before calling it done - static quality gate plus the DriveBench virtual-driver suite in Roblox Studio via Umbilical.
---

# Verify

Nothing is done until it passes this. Tools come from `rokit install`.

## 1. Static gate (every change)
```powershell
.\scripts\check.ps1
```
Runs stylua, selene, Umbilical sourcemap, luau-lsp strict analysis, Lune physics tests
(including 20 / 60 / 240 FPS invariance) and `scripts/check-docs-sync.luau`.
Must exit 0 with zero warnings. Never relax a test to make it pass.

## 2. DriveBench (runtime or physics changes)
One headless call; it opens its own hidden Studio:
```powershell
umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","RestStability","StraightAcceleration","StepSteerLeftRight","BrakeAndReverse","SuspensionDrop","ProfilerSanity"]}' --json
```
Pass when `ok == true`, `value.passed == true` and there are zero errors:
- `RestStability`: `distanceMeters < 0.5`, `minUpY > 0.98`
- `StraightAcceleration`: `peakSpeedKmh > 40`, `distanceMeters > 15`, `minUpY > 0.95`
- `StepSteerLeftRight`: `left.yawDeltaDeg < -10`, `right.yawDeltaDeg > 10`, `peakLatG > 0.15`
- `BrakeAndReverse`: `accel.peakSpeedKmh > 25`, `brakeReverse.minForwardSpeedKmh < -8`
- `SuspensionDrop`: `minUpY > 0.95`, `finalVerticalVelMs < 0.5`
- `ProfilerSanity`: no budget violations

Paste the pass/fail summary into the PR description.

## 3. Visual check (only for releases or geometry debugging)
`umbilical serve apps/demo-place/default.project.json --no-tray`, `umbilical status --wait`,
then Roblox Studio MCP `start_stop_play` + `screen_capture`, check
`umbilical logs --level error,warning`, and stop Play mode.
