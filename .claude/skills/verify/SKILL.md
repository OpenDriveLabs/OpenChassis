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
Runs the offline release asset tests (Python 3), stylua, selene, Umbilical sourcemap, luau-lsp strict analysis, Lune physics tests
(including 20 / 60 / 120 / 240 Hz fixed-step invariance) and `scripts/check-docs-sync.luau`.
Must exit 0 with zero warnings. Never relax a test to make it pass.

## 2. DriveBench (runtime changes and physics models, and before every release)
One headless call (about 3 min at the default 60 FPS cap); it opens its own hidden Studio and runs all 30 scenarios:
```powershell
.\scripts\drivebench.ps1
```
Use `-Scenarios A,B` to rerun a subset while debugging and `-Open` for a visible Studio.
A new maneuver or check must also be added to the default list in `scripts/drivebench.ps1`.
Runs are serialized machine-wide: a second run waits (up to 30 min) for the first.

Pass when the JSON has `ok == true`, the `DriveBench` step has `value.passed == true`, and every
entry in `value.scenarios` has `passed == true`. Key thresholds:
- `RestStability`: `distanceMeters < 0.5`, `minUpY > 0.98`
- `StraightAcceleration`: `peakSpeedKmh > 40`, `distanceMeters > 15`, `minUpY > 0.95`
- `StepSteerLeftRight`: `left.yawDeltaDeg < -10`, `right.yawDeltaDeg > 10`, `peakLatG > 0.15`
- `BrakeAndReverse`: `accel.peakSpeedKmh > 25`, `brakeReverse.minForwardSpeedKmh < -8`
- `SuspensionDrop`: `minUpY > 0.95`, `finalVerticalVelMs < 0.5`
- `ProfilerSanity`: no budget violations

Paste the pass count (e.g. `DriveBench 24/24`) and any failing scenario details into the PR.

## 3. Visual check (only for releases or geometry debugging)
`umbilical serve apps/demo-place/default.project.json --no-tray`, `umbilical status --wait`,
then Roblox Studio MCP `start_stop_play` + `screen_capture`, check
`umbilical logs --level error,warning`, and stop Play mode.
