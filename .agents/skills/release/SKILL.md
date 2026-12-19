---
name: release
description: Cut, verify, and publish multi-channel OpenChassis releases (canary, alpha, beta, rc, stable) with deterministic extended SemVer 2.0 versioning and 5 plug-and-play artifacts.
---

# Multi-Channel Release Runbook

Full versioning specification: [docs/architecture/versioning.md](../../docs/architecture/versioning.md).

## Version Format
`v<GEN>.<MILESTONE>.<PATCH>[-<channel>.<seq>][+b<run>.<sha7>]`

Channels in ascending stability order:
- `canary` — Automated nightly/weekly bleeding-edge builds (`-canary.<YYYYMMDD>.<n>`)
- `alpha` — Experimental physics prototypes & internal testing (`-alpha.<n>`)
- `beta` — Feature-complete testing for early adopters (`-beta.<n>`)
- `rc` — Release candidate freeze before stable (`-rc.<n>`)
- `stable` — Production release (no pre-release suffix)

## Release Artifacts
Every GitHub Release publishes:
1. `OpenChassis-Kit.rbxm` — Plug-and-play modular kit organized by Roblox service (recommended).
2. `OpenChassis.rbxm` — Pure library (`Physics` + `Core`) for `ReplicatedStorage` / advanced users.
3. `OpenChassis-TelemetryDashboard.rbxm` — Standalone telemetry plugin.
4. `OpenChassis-Ignition.rbxm` — Standalone engine ignition & starter plugin.
5. `OpenChassis-Demo.rbxl` — Clean turnkey demo place (zero internal test harnesses).
6. `SHA256SUMS.txt` — SHA-256 checksums for all artifacts.

## Steps
1. Verify local gates and full DriveBench on the target commit:
   ```powershell
   .\scripts\check.ps1
   .\scripts\bug-hunt.ps1
   .\scripts\drivebench.ps1
   ```
2. Bump version deterministically (for stable/pre-release commits):
   ```powershell
   lune run scripts/set-version.luau --version 0.9.0-beta.1
   ```
3. Update `CHANGELOG.md` and `docs/roadmap.md`, then verify `lune run scripts/check-docs-sync.luau`.
4. Commit and push (or run GitHub Actions **Release** workflow manually with inputs `version`, `channel`, and `prerelease_seq`).
5. Confirm `.github/workflows/release.yml` publishes the release with the correct `prerelease` flag and passes SHA-256 download verification via `scripts/release-assets.ps1`.
