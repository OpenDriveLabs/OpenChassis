# OpenChassis Status Dashboard

- **Current Version:** `0.2.0-alpha.1` (Clean Layered DOD Architecture, Profiler, TestTrack & DriveBench Foundation)
- **Active Phase:** Phase 1 — Clean Car via Umbilical
- **Target Next Milestone:** `v0.2.0` (Phase 1 — Clean Car via Umbilical)

## Milestone Tracker

| Phase | Target Version | Status | Deliverable |
|---|---|---|---|
| **Phase 0 — Foundation & Baseline** | `v0.1.0` | Completed | Monorepo, Rokit/Umbilical/Luau LSP/Selene/StyLua/Lune/Pesde, CI/Release/Docs workflows, ADRs `0001`–`0004`, research spec template, A-Chassis `v1.7.2-stable` imported |
| **Phase 1 — Clean Car via Umbilical** | `v0.2.0` | In Progress (`0.2.0-alpha.1`) | `alpha.1`: ADR-0005 layered DOD architecture, `Profiler` (MicroProfiler + `p50`/`p95`/`p99` + `Stats`), procedural SI `TestTrack`, `DriveBench`, Lune fuzz/GC harness, Obsidian Vault; next: decouple A-Chassis 1.7.2 scripts into `packages/core` |
| **Phase 2 — Basic Shapecast Suspension** | `v0.3.0` | Planned | Spec + pure SI spring/damper/energy-cap in Lune (20/60/240 FPS) + `Shapecast` & `ApplyImpulseAtPosition` running on the demo car in Studio |
| **Phase 3 — Basic Tires, Steering & Powertrain** | `v0.4.0` | Planned | Spec + basic longitudinal/lateral tire force, steering, braking, and simple engine/gearbox driving cleanly in Studio |
| **Phase 4 — Simcade Physics Depth** | `v0.5.0` | Planned | Spec + Pacejka Combined Slip, Load Sensitivity, wheel `ω`, Bump/Rebound, ARB, Camber/Ackermann, M/A/DCT + Turbo, `SurfaceMap`, ABS/TCS/ESC |
| **Phase 5 — Smooth Multiplayer** | `v0.6.0` | Planned | Spec + 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots, 100 ms playback buffer, `BulkMoveTo`, `CollisionMode` |
| **Phase 6 — IAS, Audio & Plugin SDK** | `v0.7.0` | Planned | Spec + `Controls` -> IAS, `Sounds` -> Audio API, `PluginContext` SDK with controlled hooks & `minCoreVersion`, official plugins |
| **Phase 7 — Public V1 Release** | `v1.0.0-rc.1` -> `v1.0.0` | Planned | Frozen public API, remove legacy `packages/achassis`, performance audit, public guides, `.rbxm`/`.rbxl` artifacts |

## Completed in Phase 0 (`v0.1.0`) & Tooling Upgrade
- Defined `MPL-2.0` license, SemVer 2.0.0 per Phase, Trunk-Based Development, and English-only engineering standards.
- Migrated project sync/build/test tooling to **Umbilical (`0.5.0`)** with automatic Studio reconnection and `windows-latest` CI/Release pipelines.
- Enforced **Research & Spec Before Code (`docs/specs/`)** and **Mandatory Roblox Studio Drive Test** gates in `AGENTS.md` and `.agents/skills/`.
- Imported official A-Chassis `v1.7.2-stable` (`lisphm/A-Chassis`) scripts into `packages/achassis/Scripts/` and mounted `A-Chassis.1.7.2.rbxm` in `apps/demo-place/default.project.json`.

## Next Actions
1. Run `umbilical doctor` and `umbilical serve apps/demo-place/default.project.json` (auto-reconnects in Studio) and verify the baseline A-Chassis 1.7.2 car drives cleanly.
2. Start Phase 1 (`v0.2.0`): author the Phase 1 spec under `docs/specs/`, then work through Issues `#6`–`#9` and drive-test every change in Roblox Studio.
