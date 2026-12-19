---
name: verify
description: Verify an OpenChassis change using the zero-bureaucracy static gate, Bug Hunter stress suite, and optional DriveBench Studio verification (Cloud Place + Umbilical + MCP).
---

# Verify

Nothing is done until the appropriate verification passes. Tools come from `rokit install` (zero Python required).

## 1. Fast Inner-Loop Gate (~2s)
Use during active iteration to check formatting, lint, strict types, Lune unit/property tests, and docs/version sync without rebuilding `.rbxm`/`.rbxl` bundles:
```powershell
.\scripts\check.ps1 -Fast
```

## 2. Full Quality & Release Artifact Gate (same as CI)
Required before finalizing any change:
```powershell
.\scripts\check.ps1
```
Runs `stylua --check`, `selene`, `luau-lsp analyze` (pure standard + Roblox strict with cached `.cache/globalTypes.d.luau`), builds all 4 release artifacts (`OpenChassis-Kit.rbxm`, `OpenChassis.rbxm`, `OpenChassis-TelemetryDashboard.rbxm`, `OpenChassis-Demo.rbxl`), runs the full Lune physics suite (including `BugHunterTests`), and runs `scripts/check-docs-sync.luau`. Must exit 0 with zero warnings.

## 3. Autonomous Bug Hunter Audit
```powershell
.\scripts\bug-hunt.ps1
```
Runs adversarial stress tests (15–360 Hz determinism, extreme `dt`, steep slope hold, high-speed step impacts, `NaN`/`Inf` bounds) plus static invariant checks across `packages/`.

## 4. DriveBench in Roblox Studio (runtime/physics changes & releases)
- Fast smoke (~35s, 6 high-signal scenarios):
  ```powershell
  .\scripts\drivebench.ps1 -Quick
  ```
- Full suite (~3 min, all scenarios — run before releases):
  ```powershell
  .\scripts\drivebench.ps1
  ```
Use `-Scenarios A,B` to target specific maneuvers and `-Open` / `-Show` for a visible Studio window.

## 5. Cloud Place Live Verification (`OpenChassis Test` + MCP)
For visual, audio, asset import, and *game feel* checks in the Cloud Place (`OpenChassis Test`):
```powershell
umbilical serve apps/demo-place/default.project.json --no-tray
umbilical status --wait
```
Then inspect instances, capture screenshots, or run playtests via Roblox Studio MCP, check `umbilical logs --level error,warning`, and stop Play mode when done.
