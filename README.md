# OpenChassis

> **Modern, FPS-independent Simcade vehicle physics and plugin platform for Roblox.**

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](./LICENSE)
[![Status: v0.1.0-alpha.1](https://img.shields.io/badge/Status-v0.1.0--alpha.1-orange.svg)](./docs/STATUS.md)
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

- **`v0.1.0` — Phase 0 (Current):** Monorepo, Rokit toolchain, CI/Release pipelines, Docs-as-Vault, ADRs, `Version` & `Units` smoke tests.
- **`v0.2.0` — Phase 1:** Pure physics core (`FixedTimestep`, Shapecast suspension math, Pacejka tires, Powertrain, ABS/TCS/ESC) + Lune multi-FPS invariance tests.
- **`v0.3.0` — Phase 2:** Roblox Runtime (`VehicleRegistry`, `Shapecast` solver, `PreRender` wheel interpolation, Studio demo car & track).
- **`v0.4.0` — Phase 3:** Smooth multiplayer (`UnreliableRemoteEvent` + `buffer` 20 Hz snapshots, `BulkMoveTo`, configurable `CollisionMode`).
- **`v0.5.0` — Phase 4:** Native IAS input, Audio API engine/tire audio, `PluginContext` SDK + official plugins.
- **`v1.0.0` — Phase 5:** Public V1 release with `.rbxm` / `.rbxl` artifacts.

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
