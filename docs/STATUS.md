# OpenChassis Status Dashboard

- **Current Version:** `0.1.0-alpha.1`
- **Active Phase:** Phase 0 — Foundation & Governance
- **Target Next Milestone:** `v0.2.0` (Phase 1 — Pure Physics Core)

## Milestone Tracker

| Phase | Target Version | Status | Summary |
|---|---|---|---|
| **Phase 0 — Foundation** | `v0.1.0-alpha.1` | In Progress | Monorepo, Rokit/Rojo/Luau LSP/Selene/StyLua/Lune/Pesde configs, CI/Release/Docs workflows, ADRs `0001`–`0004`, `Version` & `Units` smoke tests |
| **Phase 1 — Pure Physics** | `v0.2.0` | Planned | Fixed-timestep accumulator, energy-capped suspension math, Pacejka + Combined Slip + Load Sensitivity + wheel `ω`, Powertrain (torque curve, turbo, M/A/DCT), ABS/TCS/ESC, multi-FPS (20/60/240 FPS) Lune invariance tests |
| **Phase 2 — Roblox Runtime** | `v0.3.0` | Planned | `VehicleRegistry` (`CollectionService` + `TuneId`), `Shapecast` + `ApplyImpulseAtPosition`, surface mapping (`Enum.Material` + `Wetness`), `PreRender` wheel interpolation, Studio demo car & track verified via MCP |
| **Phase 3 — Smooth Multiplayer** | `v0.4.0` | Planned | 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots, 100 ms playback buffer interpolation, `BulkMoveTo`, `CollisionMode` (`None` / `KinematicSolid`) |
| **Phase 4 — IAS, Audio & Plugin SDK** | `v0.5.0` | Planned | Native Input Action System (`InputContext`/`InputAction`), native Audio API (`AudioPlayer`/`AudioEmitter`/`Wire`), `PluginContext` with controlled physics hooks & `minCoreVersion`, official plugins |
| **Phase 5 — Public V1 Release** | `v1.0.0-rc.1` -> `v1.0.0` | Planned | Frozen public API, performance audit, rigging/tuning/SDK guides, `.rbxm`/`.rbxl` release artifacts |

## Completed in Phase 0
- Defined full licensing (`MPL-2.0`), SemVer 2.0.0, Trunk-Based Development, and English-only engineering standards.
- Created toolchain manifests, CI/Release/Docs GitHub Actions, YAML Issue Forms, and PR templates.
- Documented foundational architecture in ADRs `0001`–`0004`.
- Created `Version.luau`, `Units.luau`, and initial Lune test runner.

## Next Actions
1. Run `rokit install` and `.\scripts\check.ps1` locally to verify toolchain and smoke tests.
2. Create `OpenDriveLabs` organization on GitHub and push initial Phase 0 commit.
3. Begin Phase 1 (`v0.2.0`): `FixedTimestep` accumulator and pure suspension math in `packages/physics`.
