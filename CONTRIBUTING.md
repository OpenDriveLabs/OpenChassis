# Contributing to OpenChassis

Thank you for contributing to **OpenDriveLabs/OpenChassis**!

## Engineering Principles
1. **100% English**: Code, comments, types, specs, docs, commits, and PRs are written in English.
2. **Verified Sources**: Never implement physics equations or Roblox APIs from memory. Reference official Creator Documentation and our audited physics library in [docs/research/README.md](./docs/research/README.md).
3. **Strict Luau**: Every `.luau` file begins with `--!strict` (`<= 300` lines). `packages/physics/src` and binary codecs also declare `--!native` and `--!optimize 2`.
4. **Pure Physics Separation**: `packages/physics` must run headless in Lune with zero `game`, `workspace`, or `Instance` references.
5. **Zero Scripts in Cars**: All vehicles use the `Vehicle` tag and `TuneId` attribute, driven centrally by `packages/core`.

## Branch & Commit Workflow
- `main` stays green at all times.
- Open short-lived branches (`feat/`, `fix/`, `refactor/`, `docs/`, `test/`, `chore/`) and merge via **Squash Merge**.
- Use **Conventional Commits** (`feat(physics): ...`, `fix(suspension): ...`, `docs(research): ...`).

## Versioning & Multi-Channel Releases
OpenChassis uses extended SemVer 2.0 (`v<GEN>.<MILESTONE>.<PATCH>[-<channel>.<seq>][+b<run>.<sha7>]`) across five channels: `canary`, `alpha`, `beta`, `rc`, and `stable`. See [docs/architecture/versioning.md](./docs/architecture/versioning.md).

Update versions exclusively with:
```powershell
lune run scripts/set-version.luau --version 0.9.0-beta.1
```

## Local Setup & Quality Gate
Zero Python required — everything runs via [Rokit](https://github.com/rojo-rbx/rokit):

```powershell
rokit install
umbilical plugin install
umbilical doctor

# Fast inner-loop (~2s)
.\scripts\check.ps1 -Fast

# Full gate + builds all 5 release artifacts (same as CI)
.\scripts\check.ps1

# Bug Hunter (adversarial stress/fuzz + static invariants)
.\scripts\bug-hunt.ps1

# Studio verification: fast smoke (~35s) or full suite (~3 min)
.\scripts\drivebench.ps1 -Quick
.\scripts\drivebench.ps1
```
