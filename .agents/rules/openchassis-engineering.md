# OpenChassis Workspace Engineering Rules

1. **English Only**: Write all code, type annotations, comments, docstrings, ADRs, specs, docs, commit messages, and PR descriptions in English.
2. **No AI Attribution**: Never include `Co-Authored-By` trailers or AI authorship mentions in commits, code, PRs, issues, or documentation.
3. **Research & Spec Before Code (No Coding From Memory)**: Before implementing any module or physics/behavior change, study primary references (vehicle dynamics literature, official Roblox API docs, and `packages/achassis/Scripts/`) and write a source-backed spec in `docs/specs/<module>.md` based on `docs/specs/0000-template.md`.
4. **Strict Luau**: Every `.luau` file MUST begin with `--!strict`. Physics solvers (`packages/physics`) and binary snapshot codecs MUST also use `--!native` and `--!optimize 2`.
5. **Pure Physics Boundary**: Never reference `game`, `workspace`, `Instance`, `RunService`, or any Roblox service inside `packages/physics`. Keep it 100% runnable in Lune.
6. **Zero Scripts in Cars**: Never place scripts inside vehicle `Model` instances. Use `CollectionService` tag `Vehicle` + `TuneId` attribute managed by `packages/core`.
7. **Git + Umbilical Source of Truth**: Always edit code in the repository and sync via `umbilical serve` (auto-reconnects to Roblox Studio without manual prompts). Never treat Studio-only edits as canonical source code.
8. **Mandatory Studio Drive Test Gate**: Never declare any vehicle, physics, or runtime change done until `.\scripts\check.ps1` passes AND you have synced via Umbilical, entered Play mode in Roblox Studio, driven the car (accelerate, steer, brake), and verified zero Output errors, real telemetry, and visual capture.
9. **Traceability**: Update `docs/STATUS.md` when milestones change, and write an ADR in `docs/adr/` for architectural or physics model changes.
