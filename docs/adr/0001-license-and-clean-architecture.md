# ADR-0001: License & A-Chassis 1.7.2 Living Baseline Architecture

- **Status:** Accepted (Revised 2026-12-08)
- **Date:** 2026-12-07
- **Deciders:** OpenDriveLabs

## Context
Legacy A-Chassis deployments suffer from scripts duplicated inside every vehicle model, legacy hierarchy assumptions (`ObjectValue`, `DriveSeat`-bound scripts), framerate-sensitive constraint physics, and lack of static Luau typing. At the same time, rewriting a vehicle kit in isolation without a complete, drivable vehicle baseline sacrifices A-Chassis's proven UX, feature completeness (clutch, gearboxes, gauges, sounds, aerodynamics), and rapid Studio testability.

## Decision
1. **License:** Adopt **MPL-2.0** (`Mozilla Public License 2.0`), matching the official upstream **`lisphm/A-Chassis`** repository and allowing both open-source community adoption and commercial game usage.
2. **A-Chassis 1.7.2 Living Baseline + Incremental Micro-Phase Rewrite:**
   - Import the official **A-Chassis 1.7.2** (`lisphm/A-Chassis`, tag `v1.7.2-stable`, Car edition) into the repository (`packages/achassis/` and `apps/demo-place/assets/A-Chassis.1.7.2.rbxm`) and mount it for live **Umbilical** sync so the demo vehicle remains runnable in Studio throughout development.
   - **Intentional Backward-Compatibility Break:** Do not preserve backward compatibility with legacy A-Chassis cars or third-party scripts. Incrementally rewrite A-Chassis 1.7.2 modules across small, verifiable micro-phases:
     1. Decouple scripts from inside vehicle `Model`s (`CollectionService` `"Vehicle"` tag + `TuneId` attribute, `--!strict`) via Umbilical.
     2. Build basic SI `Shapecast` + `ApplyImpulseAtPosition` suspension (`packages/physics` + `packages/core`) verified at 20/60/240 FPS and driven in Studio.
     3. Build basic tires, steering, braking, and powertrain so the car drives cleanly without legacy drive constraints.
     4. Add Simcade physics depth (Simplified Pacejka, Combined Slip, Load Sensitivity, wheel `ω`, ARB, Camber/Ackermann, M/A/DCT + Turbo, ABS/TCS/ESC).
     5. Replace default replication with 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots and `BulkMoveTo` interpolation.
     6. Migrate controls, audio, and official plugins (`Gauges`, `Sounds`, `Ignition`, `GForces`, `Aerodynamics`) to Roblox IAS, Audio API, and `PluginContext`.
     7. Freeze public V1 contracts and remove legacy `packages/achassis` scripts at `v1.0.0`.
3. **Monorepo Layout:**
   - `packages/achassis`: Upstream A-Chassis 1.7.2 (`v1.7.2-stable`, MPL-2.0) baseline reference scripts being incrementally replaced.
   - `packages/physics`: Pure `--!strict --!native --!optimize 2` Luau math with zero Roblox `Instance` dependencies, executable and testable in **Lune**.
   - `packages/core`: Centralized Roblox runtime (`VehicleRegistry`, `Shapecast`, Snapshot Network, IAS Input, Audio API, `PluginContext`).
   - `packages/plugins`: Official reference plugins built strictly on `PluginContext`.
   - `apps/demo-place`: Reference Umbilical place mounting `A-Chassis.1.7.2.rbxm` and OpenChassis runtime packages.
4. **English-Only Standard:** All code, types, specs, docs, issues, PRs, and commits are written in English.

## Consequences
### Positive
- Keeps a complete, drivable car in Roblox Studio via Umbilical from day one.
- Eliminates script duplication across spawned vehicles once Phase 1 decoupling lands.
- Breaks large physics work into small, Studio-drivable milestones backed by `docs/specs/` research.

### Negative / Trade-offs
- Legacy A-Chassis cars and third-party plugins will not work unmodified on OpenChassis V1 and must migrate to the `Vehicle` tag + `TuneId` + `PluginContext` contract.

### Update (2026-12-09)
Step 7 landed early: every A-Chassis module had been replaced, so `packages/achassis/`, `A-Chassis.1.7.2.rbxm` and the one-shot `scripts/build-demo-car.luau` converter were removed after `v0.7.0`. The baseline remains available at Git tag `achassis-baseline`; `DemoCar.rbxmx` is the maintained demo vehicle.

### Compliance & Verification
- Enforced by `AGENTS.md`, `.luaurc` (`strict`), CI (`stylua`, `selene`, `umbilical`, `luau-lsp analyze`, `lune`), `docs/specs/` for new models and contracts, and DriveBench in Roblox Studio for runtime changes and releases (rules in `AGENTS.md`).
