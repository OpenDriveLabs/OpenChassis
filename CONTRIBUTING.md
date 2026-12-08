# Contributing to OpenChassis

Thank you for contributing to **OpenDriveLabs/OpenChassis**!

## Development Principles
1. **100% English**: All code, comments, types, specs, docs, commit messages, and PRs must be written in English.
2. **Research & Spec Before Code**: Never implement physics formulas or Roblox API integrations from memory. Write a source-backed spec in `docs/specs/<module>.md` (from `docs/specs/0000-template.md`) before coding.
3. **Strict Luau**: Every `.luau` file requires `--!strict`. Physics hot paths and binary codecs also require `--!native` and `--!optimize 2`.
4. **Pure Physics Separation**: `packages/physics` must not depend on Roblox `Instance` APIs so it can be unit-tested in Lune.
5. **Zero Duplicated Car Scripts**: Never place scripts inside vehicle models. All vehicles share the centralized runtime.

## Branch & Commit Workflow (Trunk-Based)
- `main` is always green and protected by CI.
- Create short-lived branches from `main`:
  - `feat/<short-description>`
  - `fix/<short-description>`
  - `refactor/<short-description>`
  - `docs/<short-description>`
- Use **Conventional Commits**:
  - `feat(physics): add Pacejka combined slip calculation`
  - `fix(suspension): clamp rebound impulse at 20 fps`
  - `docs(spec): specify shapecast suspension equations`
- Pull requests are merged via **Squash Merge**.

## Versioning & GitHub Management
- **SemVer 2.0.0 per Phase**: `v0.X.0` closes each roadmap phase, `v0.X.0-alpha.N` / `beta.N` / `rc.N` mark incremental pre-releases within an active phase, and `v0.X.Y` is reserved for hotfixes.
- Keep `packages/core/src/Version.luau`, `pesde.toml`, `CHANGELOG.md`, and `docs/STATUS.md` synchronized with release tags (`vX.Y.Z`).
- Track work in GitHub using phase Milestones (`Phase 0` through `Phase 7`), phase labels (`phase:*`), `spec-required`, and release-note labels aligned with `.github/release.yml`.

## Architecture Decision Records (ADRs) & Specs
- Any meaningful change to physics equations, network formats, vehicle rig contracts, or the Plugin SDK must include an ADR in `docs/adr/` based on `docs/adr/0000-template.md`.
- Any subsystem or physics implementation must first have a verified spec in `docs/specs/` based on `docs/specs/0000-template.md`.

## Local Setup & Quality Gate
1. Install CLI tools using [Rokit](https://github.com/rojo-rbx/rokit) and install the Umbilical Studio plugin:
   ```powershell
   rokit install
   umbilical plugin install
   umbilical doctor
   ```
2. Run the full quality gate before opening a PR:
   ```powershell
   .\scripts\check.ps1
   ```
   This verifies formatting (`stylua --check`), linting (`selene`), sourcemap (`umbilical sourcemap`), static types (`luau-lsp analyze`), and unit/multi-FPS tests (`lune run packages/physics/tests/run.luau`).
3. **Mandatory Studio Drive Test**: Sync via `umbilical serve apps/demo-place/default.project.json`, enter Play mode in Roblox Studio, drive the car (accelerate, steer, brake), and confirm zero Output errors before marking a PR ready.
