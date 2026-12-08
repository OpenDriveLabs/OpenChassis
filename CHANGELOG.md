# Changelog

All notable changes to **OpenChassis** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- Migrated project sync, build, and sourcemap tooling from Rojo to **Umbilical (`0.5.0`)** across `rokit.toml`, `scripts/check.ps1`, `.github/workflows/ci.yml`, `.github/workflows/release.yml` (`windows-latest`), and documentation.
- Simplified the roadmap from 7 phases to **8 focused micro-phases** (`v0.1.0` through `v0.7.0` -> `v1.0.0`), separating Basic Shapecast Suspension (`v0.3.0`), Basic Tires/Steering/Powertrain (`v0.4.0`), and Simcade Physics Depth (`v0.5.0`).
- Added mandatory **Research & Spec Before Code (`docs/specs/0000-template.md`)** and **Mandatory Roblox Studio Drive Test** gates to `AGENTS.md`, `CONTRIBUTING.md`, `.agents/rules/`, and `.agents/skills/`.

## [0.1.0] - 2026-12-08

### Added
- Imported official A-Chassis `v1.7.2-stable` (`lisphm/A-Chassis`, MPL-2.0) Car scripts under `packages/achassis/Scripts/` and `A-Chassis.1.7.2.rbxm` under `apps/demo-place/assets/`.
- Mounted `A-Chassis-1.7.2` directly in `apps/demo-place/default.project.json` for Rojo syncing.

### Changed
- Revised ADR-0001, `docs/roadmap/milestones.md`, `docs/STATUS.md`, `README.md`, `CONTRIBUTING.md`, and `AGENTS.md` to rewrite OpenChassis incrementally on top of the A-Chassis 1.7.2 living baseline across a 7-phase SemVer-per-Phase roadmap (`v0.1.0` through `v0.6.0` -> `v1.0.0`).
- Scoped `.github/workflows/release.yml` formatting, linting, and sourcemap steps to `packages/physics`, `packages/core`, and `default.project.json`, matching CI.
- Promoted package and runtime version from `0.1.0-alpha.1` to `0.1.0` (`Version.luau`, `pesde.toml`), closing Phase 0.

## [0.1.0-alpha.1] - 2026-12-07

### Added
- Initialized `OpenDriveLabs/OpenChassis` monorepo layout (`packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Added toolchain configurations (`rokit.toml`, `pesde.toml`, `.luaurc`, `stylua.toml`, `selene.toml`, `default.project.json`).
- Added governance and automation (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `scripts/check.ps1`, GitHub Actions CI/Release/Docs workflows, Issue Forms, PR template, Dependabot).
- Added Docs-as-Vault (`docs/`) with roadmap (`v0.1.0` -> `v1.0.0`), live status board, units specification, and ADRs `0001` through `0004`.
- Added `.agents/` engineering rules and 3 custom skills (`luau-quality-gate`, `studio-playtest-mcp`, `vehicle-physics-spec`).
- Added core `Version.luau` single-source-of-truth module and pure `Units.luau` SI <-> Studs conversion module with Lune smoke tests.
