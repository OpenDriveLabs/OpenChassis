# OpenChassis Engineering Contract

Concise contract for contributors and **Antigravity Desktop**. Procedures live in `.agents/skills/` (`spec`, `verify`, `bug-hunter`, `release`). Status and roadmap: [docs/roadmap.md](docs/roadmap.md).

## Language & Attribution
- 100% English across the repository: code, comments, docs, commits, PRs, and issues.
- No AI attribution trailers or mentions anywhere in commits or files.

## Architecture & Code Standards
- Every `.luau` file begins with `--!strict`, has a single responsibility, and stays `<= 300` lines.
- `packages/physics/src` and binary codecs also use `--!native` and `--!optimize 2`, flat typed records, and pure functions; no `setmetatable` in hot paths (tests are exempt).
- `packages/physics` is pure Luau: zero `game`, `workspace`, `Instance`, or Roblox services. It must run headless in Lune.
- Exactly one server bootstrap and one client bootstrap (`packages/kit/src/` for users; `apps/demo-place/src/` for DriveBench). All runtime logic lives in ModuleScripts.
- Zero scripts inside vehicle Models: tag `Vehicle` + `TuneId` attribute, driven centrally by `packages/core`.
- Plugins interact exclusively through `PluginContext` (`ctx.input`, `ctx.audio`, `ctx.network`, `ctx.telemetry`, `ctx.hooks`, `ctx.cleanup`) and declare `minCoreVersion`.
- Format and lint with `stylua.toml` and `selene.toml`: zero warnings.

## Physics Invariants
- Internal SI units (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`); convert studs/RMU only through `Units`.
- Frame-rate invariance across `20 / 60 / 120 / 240 Hz` proven by fixed-timestep Lune tests. No check may depend on a host rendering above 60 FPS.
- Reference equations and conventions: `docs/physics/units-and-conventions.md`, `docs/adr/`, and the audited GTA VI physics research base in `docs/research/`.

## Before Implementing Major Changes
- Never write physics formulas or Roblox APIs from memory: cite verified sources in the PR or spec.
- New physics models, subsystems, or architecture contract changes (network codec, vehicle rig, Plugin SDK) start with a concise source-backed spec in `docs/specs/` (skill `spec`).
- Fixes, numerical guards, bounds, tooling, and docs go straight to a PR with regression tests.

## Verification & Bug Hunting
- Fast inner-loop gate: `.\scripts\check.ps1 -Fast` (~2s).
- Full static + build gate (same as CI, zero Python required): `.\scripts\check.ps1`.
- Autonomous stress/fuzz QA & static invariant audit: `.\scripts\bug-hunt.ps1` (skill `bug-hunter`).
- Studio verification: `.\scripts\drivebench.ps1 -Quick` for smoke (~35s), full `.\scripts\drivebench.ps1` before releases.
- Primary live Studio environment: Cloud Place **`OpenChassis Test`** synced via **Umbilical 0.7.1** + **Roblox Studio MCP**.

## Versioning, Channels & Git
- Conventional Commits on short-lived branches (`feat/`, `fix/`, `docs/`, `refactor/`, `test/`, `chore/`), squash-merged into `main`. Never push directly to `main` when protected.
- Extended SemVer 2.0 scheme: `v<GEN>.<MILESTONE>.<PATCH>[-<channel>.<seq>][+b<run>.<sha7>]` (`canary` < `alpha` < `beta` < `rc` < `stable`). Full spec: [docs/architecture/versioning.md](docs/architecture/versioning.md).
- Update versions cleanly via `lune run scripts/set-version.luau --version X.Y.Z[-channel.seq]`.
- Releases ship **5 plug-and-play artifacts**: `OpenChassis-Kit.rbxm`, `OpenChassis.rbxm`, `OpenChassis-TelemetryDashboard.rbxm`, `OpenChassis-Ignition.rbxm`, and `OpenChassis-Demo.rbxl`, plus `SHA256SUMS.txt`.
- Keep [docs/roadmap.md](docs/roadmap.md) and `CHANGELOG.md` updated with status changes.
