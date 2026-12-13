# OpenChassis Agent Contract

Rules for every contributor and coding agent. Procedures live in skills (`.agents/skills/`,
mirrored to `.claude/skills/`): `spec`, `verify`. Status and plan: [docs/roadmap.md](docs/roadmap.md).

## Language
- English everywhere in the repository: code, comments, docs, commits, PRs, issues.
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
- Same behaviour at 20 / 60 / 120 / 240 FPS, proven by fixed-timestep Lune tests. No check may
  depend on a host rendering above 60 FPS.
- Conventions: `docs/physics/units-and-conventions.md`. Models: ADR-0002, ADR-0003, ADR-0004, ADR-0006.

## Before code
- Never write formulas or Roblox APIs from memory: cite the source in the PR or the spec.
- A **new physics model, a new subsystem, or a change to an architecture contract** (network
  format, vehicle rig, Plugin SDK) needs a spec in `docs/specs/` (skill `spec`) and an ADR,
  reviewed by an agent other than its author, before code. One review round; a second
  only for blocking findings.
- Everything else (fixes, bounds, routine API use, tests, tooling, docs) goes straight to a PR
  with tests and cited sources.

## Done = verified (skill `verify`)
- `.\scripts\check.ps1` passes (also runs in CI on every PR).
- Changes to `packages/core` or `apps/` runtime, or to a physics model, also pass DriveBench
  (`.\scripts\drivebench.ps1`, hidden Studio, about 3 minutes); paste its summary in the PR.
- A bug that took more than one attempt gets a note in `docs/learnings/`.

## Agents and autonomy
- Roles: Claude coordinates and implements; Codex implements in parallel and reviews; Gemini
  (Antigravity) reviews and researches Roblox APIs; OpenCode free models take small chores
  (docs, links, formatting). The author of a change never reviews it.
- Agents merge their own PRs (squash) when CI passes, the required DriveBench passed and another
  agent approved. The maintainer is not asked to approve merges.
- If a model fails on quota or rate limits, the coordinator retries the task with the next
  provider: Claude -> Codex -> Gemini -> OpenCode.
- Keep [docs/roadmap.md](docs/roadmap.md) current in the PR that changes the status.

## Git and GitHub
- One issue -> one short-lived branch (`feat/`, `fix/`, `docs/`, `refactor/`, `test/`) -> one small
  PR -> squash merge. Avoid stacked PRs.
- The PR title is a Conventional Commit (`fix(physics): clamp rebound at 20 FPS`); it becomes
  the commit message and the changelog line. `feat` bumps the minor version, `fix`/`perf` the patch.
- Never push to `main` directly. Never edit versions or `CHANGELOG.md` by hand: release-please
  keeps an open release PR (`chore(release): vX.Y.Z`) with both.
- Releases: the coordinator runs the full DriveBench on the release head, builds the test place
  and a short checklist; the maintainer does a guided 5-minute Studio check and answers ok or what felt wrong; then the release PR is merged.
  The Release workflow tags it and attaches the artifacts. Roadmap = GitHub Milestones + `docs/roadmap.md`.
