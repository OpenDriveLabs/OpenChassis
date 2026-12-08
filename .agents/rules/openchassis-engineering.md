# OpenChassis Workspace Engineering Rules

1. **English Only**: Write all code, type annotations, comments, docstrings, ADRs, specs, docs, commit messages, and PR descriptions in English.
2. **No AI Attribution**: Never include `Co-Authored-By` trailers or AI authorship mentions in commits, code, PRs, issues, or documentation.
3. **Research & Spec Before Code (No Coding From Memory)**: Before implementing any module or physics/behavior change, study primary references (vehicle dynamics literature, official Roblox API docs, and `packages/achassis/Scripts/`) and write a source-backed spec in `docs/specs/<module>.md` based on `docs/specs/0000-template.md`.
4. **Clean Layered + DOD Micro-Modules (ADR-0005)**:
   - Keep every `.luau` file cohesive and **`<= 300 lines`**.
   - Every `.luau` file MUST begin with `--!strict`. `packages/physics` and binary codecs MUST also use `--!native` and `--!optimize 2` with flat typed records and pure functions (**zero `setmetatable`** in hot paths).
   - Use **Single-Entrypoint Bootstrap**: 1 `Bootstrap.server.luau` and 1 `Bootstrap.client.luau`; all logic lives in focused `ModuleScript`s.
5. **Pure Physics Boundary**: Never reference `game`, `workspace`, `Instance`, `RunService`, or any Roblox service inside `packages/physics`. Keep it 100% runnable in Lune.
6. **Zero Scripts in Cars**: Never place scripts inside vehicle `Model` instances. Use `CollectionService` tag `Vehicle` + `TuneId` attribute managed by `packages/core`.
7. **Git + Umbilical Source of Truth**: Always edit code in the repository and sync via `umbilical serve` (auto-reconnects to Roblox Studio without manual prompts). Never treat Studio-only edits as canonical source code.
8. **Mandatory Studio Drive Test Gate (Umbilical-First)**: Never declare any vehicle, physics, or runtime change done until `.\scripts\check.ps1` passes AND the single-call `umbilical test --hidden` Virtual Driver `DriveBench` suite (`RestStability`, `StraightAcceleration`, `StepSteerLeftRight`, `BrakeAndReverse`, `SuspensionDrop`) passes with real telemetry and zero errors. Reserve Roblox Studio MCP (`screen_capture`) for closing a phase milestone or targeted visual debugging.
9. **Traceability & Autonomous Sync**: Update `README.md`, `docs/STATUS.md`, `CHANGELOG.md`, `docs/index.md`, and `docs/benchmarks/` whenever milestones change, write an ADR in `docs/adr/` for architectural or physics model changes, and pass `lune run scripts/check-docs-sync.luau`.
10. **Autonomous Commit, Push & Release**: After every verified task, automatically commit on `main` (Conventional Commits, zero AI attribution) and push to `origin/main`. On milestone/patch completion, automatically push tag `vX.Y.Z` to trigger `.github/workflows/release.yml` and close the corresponding GitHub Milestone via `gh`.
