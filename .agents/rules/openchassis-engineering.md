# OpenChassis Workspace Engineering Rules

1. **English Only**: Write all code, type annotations, comments, docstrings, ADRs, docs, commit messages, and PR descriptions in English.
2. **No AI Attribution**: Never include `Co-Authored-By` trailers or AI authorship mentions in commits, code, PRs, issues, or documentation.
3. **Strict Luau**: Every `.luau` file MUST begin with `--!strict`. Physics solvers (`packages/physics`) and binary snapshot codecs MUST also use `--!native` and `--!optimize 2`.
4. **Pure Physics Boundary**: Never reference `game`, `workspace`, `Instance`, `RunService`, or any Roblox service inside `packages/physics`. Keep it 100% runnable in Lune.
5. **Zero Scripts in Cars**: Never place scripts inside vehicle `Model` instances. Use `CollectionService` tag `Vehicle` + `TuneId` attribute managed by `packages/core`.
6. **Git/Rojo Source of Truth**: Always edit code in the repository and sync via Rojo. Never treat Studio MCP edits as canonical source code.
7. **Verification & Traceability**: Run `.\scripts\check.ps1` before finishing code tasks, update `docs/STATUS.md` when milestones change, and write an ADR in `docs/adr/` for architectural or physics model changes.
