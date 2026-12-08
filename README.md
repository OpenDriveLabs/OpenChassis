# OpenChassis

> **Modern, FPS-independent Simcade vehicle physics and plugin platform for Roblox.**

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](./LICENSE)
[![Status: v0.1.0](https://img.shields.io/badge/Status-v0.1.0-blue.svg)](./docs/STATUS.md)
[![Luau: Strict](https://img.shields.io/badge/Luau---!strict-blueviolet.svg)](./.luaurc)

**OpenChassis** is a clean-architecture, open-source Simcade vehicle chassis built by **OpenDriveLabs** to bring realistic, silky-smooth driving physics to Roblox without the legacy bottlenecks of cloned car scripts, FPS-dependent suspension, or choppy multiplayer replication.

---

## Why OpenChassis?

| Capability | Legacy Vehicle Kits | OpenChassis |
|---|---|---|
| **Simulation Stability** | Physics changes between 20 / 60 / 240 FPS | **Fixed-Timestep Accumulator** + energy-capped impulses verified at **20 / 60 / 240 FPS** in Lune |
| **Suspension** | Native `SpringConstraint` jitter at high speeds | **Shapecast + `ApplyImpulseAtPosition`**, asymmetric Bump/Rebound, Anti-Roll Bars, dynamic Camber & Ackermann, **Hz + Damping Ratio** auto-tuning |
| **Tire Physics** | Basic friction heuristics | **Simplified Pacejka Magic Formula**, Combined Slip (Kamm ellipse), Tire Load Sensitivity, surface detection via `Enum.Material`, real wheel inertia (`ω`) |
| **Multiplayer Visuals** | Laggy default `NetworkOwnership` throttling | **20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots**, 100 ms playback buffer interpolated up to **240 Hz** via `BulkMoveTo` |
| **Vehicle Setup** | Duplicated scripts inside every car model | **Zero scripts in cars** — centralized runtime with `CollectionService` + `TuneId` registry |
| **Input & Audio** | Legacy `UserInputService` & `Sound` objects | Native **Input Action System (IAS)** & **Roblox Audio API** |
| **Plugins** | Ad-hoc scripts creating their own remotes/sounds | Typed **`PluginContext` SDK** with controlled physics hooks & `minCoreVersion` checks |

---

## Monorepo Structure

```text
OpenChassis/
├── packages/
│   ├── achassis/       # Upstream A-Chassis 1.7.2 (MPL-2.0) living baseline
│   ├── physics/        # Pure Luau (--!strict --!native --!optimize 2), tested in Lune
│   ├── core/           # Roblox runtime: Shapecast, Snapshot Net, IAS, Audio API, Plugin SDK
│   └── plugins/        # Official reference plugins
├── apps/
│   └── demo-place/     # Rojo demo place & reference test track
├── docs/               # Docs-as-Vault (Obsidian-compatible + VitePress ready)
└── scripts/            # Local quality gate scripts
```

---

## Roadmap

- **`v0.1.0` — Phase 0 (Released):** Monorepo, Rokit toolchain, CI/Release/Docs pipelines, Docs-as-Vault, ADRs, `Version` & `Units` smoke tests, and official A-Chassis `v1.7.2-stable` Rojo baseline.
- **`v0.2.0` — Phase 1 (Next):** Decoupling & Strict Luau (`CollectionService` `"Vehicle"` + `TuneId`, zero scripts in car models).
- **`v0.3.0` — Phase 2:** Pure physics core in SI (`FixedTimestep`, suspension math, Pacejka tires, Powertrain, ABS/TCS/ESC) + Lune 20/60/240 FPS invariance tests.
- **`v0.4.0` — Phase 3:** Roblox runtime solver (`Shapecast` + `ApplyImpulseAtPosition`, `SurfaceMap`, `PreRender` wheel interpolation, Studio demo verification).
- **`v0.5.0` — Phase 4:** Smooth multiplayer (`UnreliableRemoteEvent` + `buffer` 20 Hz snapshots, `BulkMoveTo`, configurable `CollisionMode`).
- **`v0.6.0` — Phase 5:** Native IAS input, Audio API engine/tire audio, `PluginContext` SDK + official plugins rewritten on `PluginContext`.
- **`v1.0.0` — Phase 6:** Public V1 release (frozen public API, legacy `packages/achassis` removed, `.rbxm` / `.rbxl` artifacts).

See [docs/STATUS.md](./docs/STATUS.md) and [docs/roadmap/milestones.md](./docs/roadmap/milestones.md) for live progress.

---

## Quickstart

```powershell
# 1. Install pinned Roblox/Luau CLI tools
rokit install

# 2. Run formatting, lint, strict type checks, and Lune physics tests
.\scripts\check.ps1
```

## Contributing & License

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) and [AGENTS.md](./AGENTS.md) before submitting PRs.
- Licensed under **MPL-2.0**. See [LICENSE](./LICENSE).
