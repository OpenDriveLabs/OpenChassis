# ADR-0001: License & Clean-Break Monorepo Architecture

- **Status:** Accepted
- **Date:** 2026-12-07
- **Deciders:** OpenDriveLabs

## Context
Legacy Roblox chassis kits (including classic A-Chassis deployments) suffer from tight coupling, scripts duplicated inside every vehicle model, legacy hierarchy assumptions (`ObjectValue`, `DriveSeat` scripts), and lack of static Luau typing. We want an open-source, community-first Simcade chassis with clean engineering boundaries and zero legal friction with the A-Chassis ecosystem.

## Decision
1. **License:** Adopt **MPL-2.0** (`Mozilla Public License 2.0`), matching modern open-source A-Chassis repositories and allowing both open-source community adoption and commercial game usage.
2. **Clean-Break Structure:** Break backward compatibility with legacy A-Chassis scripts and car hierarchies. Vehicles are pure 3D models tagged with `CollectionService` (`Vehicle`) and a `TuneId` attribute — **zero scripts inside vehicle models**.
3. **Monorepo Layout:**
   - `packages/physics`: Pure `--!strict --!native --!optimize 2` Luau math with zero Roblox `Instance` dependencies, executable and testable in **Lune**.
   - `packages/core`: Centralized Roblox runtime (Shapecast, Snapshot Network, IAS Input, Audio API, Plugin SDK).
   - `packages/plugins`: Official reference plugins built strictly on `PluginContext`.
   - `apps/demo-place`: Reference Rojo place, test track, and demo vehicles.
4. **English-Only Standard:** All code, types, docs, issues, PRs, and commits are written in English.

## Consequences
### Positive
- Eliminates script duplication across hundreds of spawned vehicles.
- Enables millisecond headless testing of all physics equations in Lune CI.
- Clean separation makes `packages/physics` reusable across future `OpenDriveLabs` projects (e.g., `OpenMoto`).

### Negative / Trade-offs
- Existing A-Chassis cars and legacy plugins require migration to the new rig/Tune/PluginContext format.

### Compliance & Verification
- Enforced by `AGENTS.md`, `.luaurc` (`strict`), CI (`stylua`, `selene`, `luau-lsp analyze`, `lune`), and PR checklist.
