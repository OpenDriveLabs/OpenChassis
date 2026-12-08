# Changelog

All notable changes to **OpenChassis** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0-alpha.1] - 2026-12-07

### Added
- Initialized `OpenDriveLabs/OpenChassis` monorepo layout (`packages/physics`, `packages/core`, `packages/plugins`, `apps/demo-place`).
- Added toolchain configurations (`rokit.toml`, `pesde.toml`, `.luaurc`, `stylua.toml`, `selene.toml`, `default.project.json`).
- Added governance and automation (`AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `scripts/check.ps1`, GitHub Actions CI/Release/Docs workflows, Issue Forms, PR template, Dependabot).
- Added Docs-as-Vault (`docs/`) with roadmap (`v0.1.0` -> `v1.0.0`), live status board, units specification, and ADRs `0001` through `0004`.
- Added `.agents/` engineering rules and 3 custom skills (`luau-quality-gate`, `studio-playtest-mcp`, `vehicle-physics-spec`).
- Added core `Version.luau` single-source-of-truth module and pure `Units.luau` SI <-> Studs conversion module with Lune smoke tests.
