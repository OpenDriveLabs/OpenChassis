---
name: autonomous-release-sync
description: Mandatory autonomous commit, documentation synchronization, GitHub push, SemVer tagging, and Milestone closure workflow after every verified task or milestone.
---

# Autonomous Release & Docs Synchronization

Never leave verified work unpushed, leave documentation out of sync, or ask the user to run manual `git` / `gh` commands. Execute this closeout automatically whenever a task or phase finishes.

## 1. After Every Verified Code or Doc Change
1. Run `.\scripts\check.ps1` (must exit `0`, including `lune run scripts/check-docs-sync.luau`).
2. If `packages/` or `apps/` runtime/physics changed, pass `umbilical test apps/demo-place/default.project.json --hidden ...` (`DriveBench` zero errors).
3. Inspect `git status -sb` to confirm no stray/temp files exist.
4. Stage and commit directly to `main` using Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `ci:`, `refactor:`, `perf:`, `test:`) in 100% English with **zero AI attribution / zero `Co-Authored-By` trailers**.
5. Run `git push origin main`.

## 2. When Closing a Phase or Patch Release (`vX.Y.Z`)
1. Synchronize the version string across all single-source-of-truth files:
   - `packages/core/src/Shared/Version.luau`
   - `pesde.toml`
   - `README.md` (status badge + roadmap phase entry)
   - `docs/STATUS.md` (`Current Version`, `Active Phase`, `Target Next Milestone`, `Milestone Tracker`, `Next Actions`)
   - `CHANGELOG.md` (`## [X.Y.Z] - YYYY-MM-DD`)
   - `docs/index.md` (new spec links)
   - `docs/specs/<module>.md` (`Status: Verified`)
   - `docs/benchmarks/baselines.json`
   - `packages/physics/tests/run.luau` (`Version` test assertions)
2. Pass `.\scripts\check.ps1` (including `check-docs-sync.luau`) and `umbilical test --hidden`.
3. Commit and push `main`.
4. Tag and push the release:
   ```powershell
   git tag -a vX.Y.Z -m "Release vX.Y.Z"
   git push origin vX.Y.Z
   ```
   This automatically triggers `.github/workflows/release.yml` to build and publish `OpenChassis.rbxm` and `OpenChassis-Demo.rbxl`.
5. Close the matching GitHub Milestone via `gh api`:
   ```powershell
   gh api -X PATCH repos/OpenDriveLabs/OpenChassis/milestones/<NUMBER> -f state=closed
   ```
6. Verify CI & Release workflows started/passed cleanly via `gh run list --repo OpenDriveLabs/OpenChassis --limit 3`.
