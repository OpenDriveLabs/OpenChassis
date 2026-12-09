---
name: release
description: Cut an OpenChassis release vX.Y.Z - version bump PR, maintainer approval, tag, GitHub Release with artifacts and milestone closure.
---

# Release

A release ships when a Milestone's issues are done, not after every task. It needs maintainer approval.
Versions: `vX.Y.0` for features, `vX.Y.Z` for fixes only. No phases.

## 1. Release PR (branch `release/vX.Y.Z`)
Set the version in:
- `packages/core/src/Shared/Version.luau` (`Version.STRING`)
- `pesde.toml`
- `README.md` status badge
- `CHANGELOG.md`: rename `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD` and add a fresh empty `## [Unreleased]`
- `packages/physics/tests/run.luau` version assertions
- `docs/benchmarks/baselines.json` if DriveBench numbers changed

Run skill `verify` (static gate + DriveBench). Open the PR titled `chore(release): vX.Y.Z`
with label `ignore-for-release` (it needs no issue and no `[Unreleased]` line) and wait for the
maintainer to merge it.

## 2. After the merge
```powershell
git switch main; git pull
git tag -a vX.Y.Z -m "vX.Y.Z"
git push origin vX.Y.Z
```
The tag triggers `.github/workflows/release.yml`, which builds `OpenChassis.rbxm` and
`OpenChassis-Demo.rbxl` and writes release notes from the merged PR titles.

## 3. Close out
- Check the run: `gh run list --limit 3`.
- Close the Milestone: `gh api -X PATCH repos/OpenDriveLabs/OpenChassis/milestones/<N> -f state=closed`.
