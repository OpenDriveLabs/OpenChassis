# OpenChassis Agent Contract

Rules for every contributor and coding agent. Step-by-step procedures live in skills
(`.agents/skills/`, mirrored to `.claude/skills/`): `spec`, `verify`.

## Language
- English everywhere: code, comments, docs, commits, PRs, issues.
- No AI attribution: no `Co-Authored-By` trailers or AI mentions anywhere.

## Code (ADR-0005)
- Every `.luau` file starts with `--!strict`, has one responsibility and stays <= 300 lines.
- `packages/physics/src` and binary codecs also use `--!native` and `--!optimize 2`,
  flat typed records and pure functions; no `setmetatable` in hot paths (tests are exempt).
- `packages/physics` is pure Luau: no `game`, `workspace`, `Instance` or services. It must run in Lune.
- One `Bootstrap.server.luau` and one `Bootstrap.client.luau`; all logic lives in ModuleScripts.
- No scripts inside vehicle Models: tag `Vehicle` + `TuneId` attribute, driven by `packages/core`.
- Plugins go through `PluginContext` (`ctx.input`, `ctx.audio`, `ctx.network`, `ctx.telemetry`,
  `ctx.hooks`, `ctx.cleanup`) and declare `minCoreVersion`; never their own remotes, sounds or input.
- Format and lint with `stylua.toml` and `selene.toml`: zero warnings.

## Physics
- SI units inside physics (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`); convert studs only via `Units`.
- Same behaviour at 20 / 60 / 240 FPS: fixed-timestep accumulator, energy-capped damping.
- Conventions: `docs/physics/units-and-conventions.md`. Models: ADR-0002, ADR-0003, ADR-0004.

## Before code
- Physics or Roblox API work starts with a source-backed spec in `docs/specs/` (skill `spec`),
  checked by a reviewer other than its author before code. Never write formulas or APIs from memory.
- A small bound or guard found while testing may land with its spec update in the same PR.
- A physics model or architecture change also needs an ADR in `docs/adr/`.
- Git + Umbilical are the source of truth; never keep Studio-only edits.

## Done = verified (skill `verify`)
- `.\scripts\check.ps1` passes.
- Runtime or physics changes also pass DriveBench (`.\scripts\drivebench.ps1`); paste its summary in the PR.
- A bug that took more than one attempt gets a note in `docs/learnings/`.

## Git and GitHub
- One issue -> one short-lived branch (`feat/`, `fix/`, `docs/`, `refactor/`) -> one small PR -> squash merge.
- The PR title is a Conventional Commit (`fix(physics): clamp rebound at 20 FPS`); it becomes
  the commit message and the changelog line. `feat` bumps the minor version, `fix`/`perf` the patch.
- Never push to `main` directly. Never edit versions or `CHANGELOG.md` by hand: release-please
  keeps an open release PR (`chore(release): vX.Y.Z`) with both.
- A release ships when the maintainer, after testing it in Studio, merges that PR; the Release
  workflow then tags it and attaches the build artifacts. Roadmap = GitHub Milestones.
