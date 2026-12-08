# OpenChassis Engineering Contract

This file defines mandatory rules for every contributor and coding agent working in `OpenDriveLabs/OpenChassis`.

## 1. Language & Style
- **100% English everywhere**: code, types, comments, docstrings, ADRs, documentation, issues, PRs, and commit messages.
- **Authorship hygiene**: Never add AI `Co-Authored-By` trailers or AI attribution in commits, code, PRs, issues, or docs. Every commit belongs solely to the repository author.

## 2. Luau Standards & Architecture (ADR-0005)
- **Clean Layered + Data-Oriented Design (DOD) + Single-Entrypoint Micro-Modules**:
  - Every `.luau` file MUST have one focused responsibility and stay **`<= 300 lines`**.
  - Every `.luau` file MUST begin with `--!strict`.
  - Hot-path simulation and binary serialization modules in `packages/physics` and `packages/core` network codecs MUST also include `--!native` and `--!optimize 2` and use flat typed records (`export type`) + pure functions (**zero `setmetatable` OOP** in hot paths).
  - Runtime uses a **Single-Entrypoint Bootstrap**: 1 `Bootstrap.server.luau` (`ServerScriptService/OpenChassisServer`) and 1 `Bootstrap.client.luau` (`StarterPlayerScripts/OpenChassisClient`); all logic lives in modular `ModuleScript`s (`Core/Shared`, `Core/Server`, `Core/Client`, `Core/SDK`).
  - Use the modern Luau New Type Solver and native `vector` / `buffer` libraries where appropriate.
  - Follow `stylua.toml` and `selene.toml` with zero warnings or errors.

## 3. Architectural Boundaries
- `packages/physics` MUST remain pure Luau with zero Roblox `Instance` or engine service dependencies so it runs identically in **Lune** and **Roblox Studio**.
- **Zero scripts inside vehicle `Model` instances**: vehicles are pure 3D assemblies tagged with `CollectionService` (`Vehicle`) and configured via `TuneId` attributes and centralized `Tune` modules.
- **Git + Umbilical** is the single source of truth for all code (`umbilical serve` auto-reconnects to Roblox Studio with zero manual prompts). Never treat Studio-only edits as canonical.
- **Research & Spec Before Code (No Coding From Memory)**: Before implementing any subsystem or physics behavior, study primary sources (official Roblox API docs, vehicle dynamics equations, and `packages/achassis/Scripts/`) and author a verified spec in `docs/specs/<module>.md` (using `docs/specs/0000-template.md`).
- Use `umbilical` (`serve`, `status --wait`, `logs`, `eval`, `test`) and Roblox Studio MCP for **Studio Ops** (rig inspection, playtests, driving input simulation, console verification, telemetry probes, and captures).
- Plugins MUST interact through `PluginContext` (`ctx.input`, `ctx.audio`, `ctx.network`, `ctx.telemetry`, `ctx.hooks`, `ctx.cleanup`) and declare `minCoreVersion` — never create standalone `RemoteEvent`, `Sound`, or raw input bindings.

## 4. Physics & Multiplayer Invariants
- All internal physics math uses **SI units** (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`). Convert to/from Roblox `studs` strictly at boundaries via `Units`.
- Gameplay physics MUST remain invariant across **20 / 60 / 240 FPS** using the fixed-timestep accumulator and energy-capped impulse suspension.
- Remote vehicles use `UnreliableRemoteEvent` + binary `buffer` snapshots (`workspace:GetServerTimeNow()`) interpolated in `PreRender` via `workspace:BulkMoveTo`.

## 5. Governance, Versioning & Quality Gate
- **Branching**: Trunk-Based Development (`main` always green; short-lived `feat/`, `fix/`, `refactor/`, `docs/` branches; Squash Merge).
- **Commits**: Conventional Commits (`feat:`, `fix:`, `refactor:`, `perf:`, `docs:`, `test:`, `chore:`, `ci:`).
- **Versioning**: Strict SemVer 2.0.0 per Phase (`v0.X.0` closes a phase, `v0.X.0-alpha.N`/`beta.N`/`rc.N` for incremental pre-releases, `v0.X.Y` for hotfixes; `Version.luau` + `pesde.toml` kept in sync with `vX.Y.Z` tags) and `CHANGELOG.md` (Keep a Changelog).
- **GitHub Tracking**: Organize work with phase Milestones (`Phase 0`–`Phase 7`) and standardized labels (`phase:*`, `spec-required`, and `.github/release.yml` categories).
- **ADRs**: Any architectural or physics model change requires an ADR under `docs/adr/` and an update to `docs/STATUS.md`.
- **Quality Gate**: Run `.\scripts\check.ps1` (`stylua --check`, `selene`, `umbilical sourcemap`, `luau-lsp analyze`, `lune run packages/physics/tests/run.luau`) before completing any code change.
- **Mandatory Studio Drive Test**: Never report a vehicle/runtime feature as working or complete without syncing via Umbilical, entering Play mode in Roblox Studio, driving the car (accelerate, steer, brake), and confirming zero Output errors + telemetry + visual capture.
