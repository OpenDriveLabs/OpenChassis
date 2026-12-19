# Versioning & Multi-Channel Release Specification

OpenChassis uses a deterministic, **SemVer 2.0.0–compliant** extended versioning scheme designed for clear stability guarantees, immutable CI provenance, and multi-channel testing tiers.

## Format

```text
v<GEN>.<MILESTONE>.<PATCH>[-<channel>.<seq>][+b<run>.<sha7>]
```

Examples:
- `v0.9.0-canary.20261219.1+b142.a1b2c3d` — Automated bleeding-edge canary snapshot
- `v2.0.0-alpha.1+b205.7c8d9e0` — Experimental Next-Gen physics prototype
- `v1.0.0-beta.3+b248.3f4e5a6` — Feature-complete beta for early-adopter games
- `v1.0.0-rc.1+b260.9b0c1d2` — Release candidate freeze awaiting final Studio soak
- `v1.0.0` (with build provenance `1.0.0+b265.1a2b3c4`) — Production stable release

## Component Semantics

| Segment | Name | Meaning | Bump Rule |
|---|---|---|---|
| `GEN` | Major / Engine Generation | Core physics architecture & SDK contract compatibility (`0` = Simcade foundation, `1` = Production Simcade Platform & Kit, `2` = Next-Gen GTA VI Physics Engine) | Breaking API/rig/codec contract or generational physics engine shift |
| `MILESTONE` | Minor / Capability | Backwards-compatible physics subsystem, plugin SDK capability, or tuning feature | New feature (`feat:` Conventional Commit) |
| `PATCH` | Patch / Calibration | Bug fixes, numerical guards, stability clamping, performance & calibration updates | Fix or perf (`fix:`, `perf:` Conventional Commit) |
| `channel` | Stability Channel | Release maturity tier; strictly ordered `canary < alpha < beta < rc < stable` | Determined by release promotion |
| `seq` | Channel Sequence | Monotonically increasing identifier (`<YYYYMMDD>.<n>` for `canary`; integer `1, 2, 3...` for `alpha`, `beta`, `rc`) | Incremented per cut in that channel |
| `+b<run>.<sha7>` | Build Metadata | Immutable GitHub Actions run number + 7-char Git commit SHA; **ignored in SemVer precedence** per SemVer 2.0.0 §10 | Stamped automatically during release build |

## Stability Channels & Tester Tiers

| Channel | Tag Pattern | GitHub Release Flag | Target Audience | Entry Gate |
|---|---|---|---|---|
| **Canary** | `vX.Y.Z-canary.YYYYMMDD.N` | `prerelease: true` | Core contributors & automated smoke | `check.ps1` + `bug-hunt.ps1` |
| **Alpha** | `vX.Y.Z-alpha.N` | `prerelease: true` | Internal physics testers | `check.ps1` + `bug-hunt.ps1` + `drivebench.ps1 -Quick` |
| **Beta** | `vX.Y.Z-beta.N` | `prerelease: true` | Early adopters & community test servers | Full `check.ps1` + `bug-hunt.ps1` + full `drivebench.ps1` |
| **RC** | `vX.Y.Z-rc.N` | `prerelease: true` | Production pre-flight verification | Feature freeze + full `drivebench.ps1` + clean install test |
| **Stable** | `vX.Y.Z` | `prerelease: false` (`Latest`) | All Roblox experiences | RC sign-off + 5-minute Studio *game feel* check |

## Precedence Rules (SemVer 2.0.0 §11)

1. Compare `GEN`, `MILESTONE`, then `PATCH` numerically (`2.0.0 > 1.10.0 > 1.9.0`).
2. A stable release (no prerelease suffix) always ranks higher than any prerelease of the same `GEN.MILESTONE.PATCH`.
3. When both versions have prerelease identifiers:
   - Known channels compare strictly by maturity rank: `canary (0) < alpha (1) < beta (2) < rc (3) < stable (4)`.
   - Dot-separated identifiers compare left to right; numeric identifiers compare numerically (`beta.10 > beta.2`), non-numeric identifiers compare lexically in ASCII sort order, and numeric identifiers have lower precedence than non-numeric ones.
4. Build metadata (`+b<run>.<sha7>`) never affects precedence (`1.0.0+b10 == 1.0.0+b99`).

## Updating Versions

Never manually edit version strings across multiple files. Run:

```powershell
lune run scripts/set-version.luau --version 0.9.0-beta.1
# Optional CI provenance metadata:
lune run scripts/set-version.luau --version 0.9.0-beta.1 --build b142.a1b2c3d
```

This atomically updates:
- `packages/core/src/Shared/Version.luau` (`MAJOR`, `MINOR`, `PATCH`, `PRERELEASE`, `CHANNEL`, `BUILD`, `STRING`, `FULL`)
- `pesde.toml` (`version` without `+build` metadata for registry compatibility)

`scripts/check-docs-sync.luau` enforces consistency in every CI run.

## Published Artifacts per Release

Every release on any channel attaches:
- `OpenChassis-Kit.rbxm` — Modular drag-and-drop kit grouped by Roblox service
- `OpenChassis.rbxm` — Pure library (`Physics` + `Core`) for `ReplicatedStorage`
- `OpenChassis-TelemetryDashboard.rbxm` — Optional standalone telemetry plugin
- `OpenChassis-Ignition.rbxm` — Optional standalone engine ignition and starter plugin
- `OpenChassis-Demo.rbxl` — Clean turnkey demo place (zero internal test harnesses)
- `SHA256SUMS.txt` — SHA-256 verification manifest
