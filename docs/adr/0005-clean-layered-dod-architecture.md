# ADR-0005: Clean Layered + Data-Oriented Design (DOD) + Single-Entrypoint Micro-Modules

- **Status:** Accepted
- **Date:** 2026-12-08
- **Deciders:** OpenDriveLabs

## Context
Large monolithic scripts and deep metatable-based OOP hierarchies make Roblox vehicle frameworks hard to read, optimize under `--!native --!optimize 2`, unit-test in Lune, and maintain across client/server boundaries. As OpenChassis moves from Phase 0 into active implementation, the codebase needs a strict, scalable Luau architecture across both the local repository and the Roblox `DataModel`.

## Decision
1. **Clean Layered + Data-Oriented Design (DOD):**
   - Separate the runtime into pure math (`packages/physics`) and Roblox engine orchestration (`packages/core` layered into `Shared/`, `Server/`, `Client/`, `SDK/`).
   - Inside `packages/physics` and hot-path simulation/codec loops, use **flat typed records (`export type`) + pure functions** (zero `setmetatable` / `__index` chains) to maximize `--!native --!optimize 2` throughput and avoid per-frame Garbage Collector churn.
2. **Micro-Modules With Hard Line Cap (`<= 300 lines`):**
   - Every `.luau` file MUST have one cohesive responsibility (target 50–250 lines) and MUST NOT exceed **300 lines**. If a module approaches 300 lines, split it into focused submodules.
3. **Single-Entrypoint Bootstrap:**
   - The runtime uses exactly **one server entrypoint** (`Bootstrap.server.luau` in `ServerScriptService/OpenChassisServer`) and **one client entrypoint** (`Bootstrap.client.luau` in `StarterPlayerScripts/OpenChassisClient`), each ~15–30 lines delegating to `ModuleScript`s.
4. **Canonical Local-to-DataModel Mapping (`apps/demo-place`):**
   - `ReplicatedStorage/OpenChassis/Physics` ← `packages/physics/src`
   - `ReplicatedStorage/OpenChassis/Core` ← `packages/core/src` (`Shared/`, `Server/`, `Client/`, `SDK/`)
   - `ServerScriptService/OpenChassisServer` ← `apps/demo-place/src/server` (`Bootstrap.server.luau` + server test/bench modules)
   - `StarterPlayerScripts/OpenChassisClient` ← `apps/demo-place/src/client` (`Bootstrap.client.luau`)
   - `Workspace/Vehicles` ← pure 3D vehicle `Model`s (zero scripts once decoupled in Phase 1)
   - `Workspace/TestTrack` ← procedural SI test track generated at server boot

## Consequences
### Positive
- Modules stay small, readable, strictly typed (`--!strict`), and easy to test individually.
- Hot-path physics avoids metatable dispatch and table allocation overhead.
- Clear deterministic boot order via single server/client entrypoints.

### Negative / Trade-offs
- Requires discipline to split growing modules rather than adding helpers into one file.

### Compliance & Verification
- Enforced by `AGENTS.md`, `.agents/rules/openchassis-engineering.md`, `luau-lsp analyze` (`strict`), `selene`, `stylua`, and module line-count checks during reviews.
