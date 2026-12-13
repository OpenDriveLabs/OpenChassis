# OpenChassis

> **Modern, FPS-independent Simcade vehicle physics and plugin platform for Roblox.**

[![Release](https://img.shields.io/github/v/release/OpenDriveLabs/OpenChassis?label=release&color=brightgreen)](https://github.com/OpenDriveLabs/OpenChassis/releases/latest)
[![CI](https://github.com/OpenDriveLabs/OpenChassis/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/OpenDriveLabs/OpenChassis/actions/workflows/ci.yml)
[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](./LICENSE)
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
│   └── demo-place/     # Umbilical demo place & reference test track
├── docs/
│   ├── adr/            # Architecture Decision Records (incl. ADR-0005 Layered DOD)
│   ├── benchmarks/     # Performance budgets & recorded DriveBench / Lune baselines
│   ├── learnings/      # Obsidian Vault root-cause engineering memory
│   └── specs/          # Research & math specs for new models and contracts
└── scripts/            # Local quality gate scripts
```

---

## Status & Roadmap

- **Current release:** shown in the release badge above; it includes the capabilities listed in the table.
- **What changed in each version:** [CHANGELOG.md](./CHANGELOG.md) and [GitHub Releases](https://github.com/OpenDriveLabs/OpenChassis/releases).
- **What comes next:** [docs/roadmap.md](./docs/roadmap.md) (status, next steps, blockers) and [GitHub Milestones](https://github.com/OpenDriveLabs/OpenChassis/milestones). The next one is `v0.9.0`: an installable ignition plugin.

---

## Quickstart

```powershell
# 1. Install pinned Roblox/Luau CLI tools (including Umbilical)
rokit install

# 2. Install the Umbilical Studio plugin (auto-reconnects with zero prompts)
umbilical plugin install
umbilical doctor

# 3. Run release asset tests (needs Python 3), formatting, lint, type checks, and Lune tests
.\scripts\check.ps1

# 4. Sync the demo place into Roblox Studio
umbilical serve apps/demo-place/default.project.json
```

## Contributing & License

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) and [AGENTS.md](./AGENTS.md) before submitting PRs.
- Licensed under **MPL-2.0**. See [LICENSE](./LICENSE).
- OpenChassis started as a rewrite of [A-Chassis 1.7.2](https://github.com/lisphm/A-Chassis) (MPL-2.0), and the demo car is derived from its model. The original baseline is kept at Git tag `achassis-baseline`.
