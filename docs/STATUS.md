# OpenChassis Status Dashboard

- **Current Version:** `0.1.0` (Phase 0 Released — A-Chassis 1.7.2 Rojo Baseline)
- **Active Phase:** Phase 1 — Decoupling & Strict Luau
- **Target Next Milestone:** `v0.2.0` (Phase 1 — Decoupling & Strict Luau)

## Milestone Tracker

| Phase | Target Version | Status | Summary |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Rojo/Luau LSP/Selene/StyLua/Lune/Pesde configs, CI/Release/Docs workflows, ADRs `0001`–`0004`, `Version` & `Units` smoke tests, official A-Chassis `v1.7.2-stable` imported into `packages/achassis` & `apps/demo-place` |
| **Phase 1 — Decoupling & Strict Luau** | `v0.2.0` | Next / Planned | Extract scripts from the A-Chassis 1.7.2 vehicle `Model` into `packages/core` (`CollectionService` `"Vehicle"` + `TuneId`, zero scripts in car models, `--!strict`) |
| **Phase 2 — Pure Physics Core (SI + Lune)** | `v0.3.0` | Planned | Pure SI `packages/physics` (`FixedTimestep`, `Suspension`, Pacejka `Tire`, `Powertrain`, `Assists`) + 20/60/240 FPS Lune invariance suite |
| **Phase 3 — Roblox Runtime Solver** | `v0.4.0` | Planned | Replace A-Chassis constraint/drive solver with `Shapecast` + `ApplyImpulseAtPosition`, `SurfaceMap`, `PreRender` wheel interpolation, Studio MCP validation |
| **Phase 4 — Smooth Multiplayer** | `v0.5.0` | Planned | 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots, 100 ms playback buffer interpolation, `BulkMoveTo`, `CollisionMode` (`None` / `KinematicSolid`) |
| **Phase 5 — IAS, Audio & Plugin SDK** | `v0.6.0` | Planned | Migrate `Controls` -> IAS, `Sounds` -> Audio API, `PluginContext` with controlled physics hooks & `minCoreVersion`, official A-Chassis plugins rewritten on `PluginContext` |
| **Phase 6 — Public V1 Release** | `v1.0.0-rc.1` -> `v1.0.0` | Planned | Frozen public API, remove legacy `packages/achassis`, performance audit, rigging/tuning/SDK guides, `.rbxm`/`.rbxl` release artifacts |

## Completed in Phase 0 (`v0.1.0`)
- Defined full licensing (`MPL-2.0`), SemVer 2.0.0 per Phase, Trunk-Based Development, and English-only engineering standards.
- Created toolchain manifests, CI/Release/Docs GitHub Actions, YAML Issue Forms, PR templates, `.gitattributes`, and local `check.ps1`.
- Documented architecture in ADRs `0001`–`0004` (with ADR-0001 revised for the A-Chassis 1.7.2 living baseline) and aligned the 7-phase roadmap.
- Imported official A-Chassis `v1.7.2-stable` (`lisphm/A-Chassis`) scripts into `packages/achassis/Scripts/` and mounted `A-Chassis.1.7.2.rbxm` in `apps/demo-place/default.project.json`.

## Next Actions
1. Start `rojo serve apps/demo-place/default.project.json` when ready to sync `A-Chassis-1.7.2` into Roblox Studio and verify the baseline car drives cleanly.
2. Begin Phase 1 (`v0.2.0`): decouple A-Chassis 1.7.2 scripts out of the car `Model` into `packages/core` (`CollectionService` `"Vehicle"` + `TuneId`, `--!strict`) via the Phase 1 GitHub issues.
