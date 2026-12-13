# Contributing to OpenChassis

Thank you for contributing to **OpenDriveLabs/OpenChassis**!

## Development Principles
1. **100% English**: All code, comments, types, specs, docs, commit messages, and PRs must be written in English.
2. **Sources, not memory**: Never implement physics formulas or Roblox API integrations from memory. A new physics model, a new subsystem, or a change to an architecture contract (network format, vehicle rig, Plugin SDK) starts with a source-backed spec in `docs/specs/<module>.md` (from `docs/specs/0000-template.md`) and an ADR; everything else goes straight to a PR with tests and cited sources.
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
- Every PR links an issue and uses a Conventional Commit title; that title becomes the commit message and the changelog line.
- Pull requests are merged via **Squash Merge**; nobody pushes to `main` directly.

## Versioning & GitHub Management
- **SemVer 2.0.0, versions only (no phases)**: `vX.Y.0` adds features, `vX.Y.Z` only fixes.
- **Roadmap** = GitHub Milestones (one per upcoming version) and [docs/roadmap.md](./docs/roadmap.md). **History** = `CHANGELOG.md` and GitHub Releases.
- Releases are automated with [release-please](https://github.com/googleapis/release-please): it keeps an
  open `chore(release): vX.Y.Z` pull request with the version bump and the generated changelog. Merging
  it, after a full DriveBench run on the release head and a guided 5-minute check in Roblox Studio, tags the version and publishes the release with its artifacts.
  Never edit versions or `CHANGELOG.md` by hand.

## Architecture Decision Records (ADRs) & Specs
- A new physics model, a new subsystem, or a change to an architecture contract (network format, vehicle rig, Plugin SDK) needs a reviewed spec in `docs/specs/` (from `docs/specs/0000-template.md`) and an ADR in `docs/adr/` (from `docs/adr/0000-template.md`) before code.
- Fixes, bounds and routine API use need neither; they cite their sources in the PR.

## Local Setup & Quality Gate
1. Install CLI tools using [Rokit](https://github.com/rojo-rbx/rokit) and install the Umbilical Studio plugin:
   ```powershell
   rokit install
   umbilical plugin install
   umbilical doctor
   ```
   The quality gate also needs Python 3 on `PATH` as `python`.
2. Run the full quality gate before opening a PR:
   ```powershell
   .\scripts\check.ps1
   ```
   This verifies the offline release asset tests (`scripts/test_release_assets.py`), formatting (`stylua --check`), linting (`selene`), sourcemap (`umbilical sourcemap`), static types (`luau-lsp analyze`), and unit/multi-FPS tests (`lune run packages/physics/tests/run.luau`).
3. **DriveBench for runtime changes and physics models**: run `.\scripts\drivebench.ps1` (headless virtual driver, all scenarios; see the `verify` skill) and paste its summary into the PR.
