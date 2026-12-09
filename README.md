# OpenChassis

> **Modern, FPS-independent Simcade vehicle physics and plugin platform for Roblox.**

[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](./LICENSE)
[![Status: v0.7.0](https://img.shields.io/badge/Status-v0.7.0-brightgreen.svg)](./docs/STATUS.md)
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
│   └── demo-place/     # Umbilical demo place & reference test track
├── docs/
│   ├── adr/            # Architecture Decision Records (incl. ADR-0005 Layered DOD)
│   ├── benchmarks/     # Performance budgets & recorded DriveBench / Lune baselines
│   ├── learnings/      # Obsidian Vault root-cause engineering memory
│   ├── specs/          # Mandatory research & math specs before coding
│   └── roadmap/        # Versioned micro-phase milestones
└── scripts/            # Local quality gate scripts
```

---

## Roadmap

- **`v0.1.0` — Phase 0 (Released):** Monorepo, Rokit + Umbilical toolchain, CI/Release/Docs pipelines, Docs-as-Vault, ADRs, research spec template, `Version` & `Units` smoke tests, and A-Chassis `v1.7.2-stable` baseline.
- **`v0.2.0` -> `v0.2.1` — Phase 1 (Released):** Clean Layered DOD architecture (`ADR-0005`), `VehicleRegistry` (`CollectionService` + `TuneId`), zero-script `DemoCar`, `Profiler`, infinite tiled Proving Ground & Virtual Driver `DriveBench`.
- **`v0.3.0` — Phase 2 (Released):** Pure SI `FixedTimestep` + `Suspension` solver (20 / 60 / 240 FPS), `Workspace:Spherecast` + `ApplyImpulseAtPosition` + `Motor6D` `PreRender` visual wheel sync, verified on drops, bumps, and 15° slopes.
- **`v0.4.0` — Phase 3 (Released):** Pure SI `Tire`, `Steering` (Ackermann), and `Powertrain` (3-point curve + 6-speed gearbox) modules verified at 20 / 60 / 240 FPS in Lune and integrated via `VehicleDriveController`, removing legacy A-Chassis drive controllers.
- **`v0.5.0` -> `v0.5.2` — Phase 4 (Released):** Simcade physics depth (`PacejkaTire`, `SurfaceMap`, `ForcedInduction`, `Assists`, ARB/Camber) + `v0.5.1`/`v0.5.2` stability & collision hotfixes (`#CollisionHull`, uniaxial suspension impulse without obstacle boost, zero-impulse seat entry, `PreRender` visual smoothing, `F8` `DebugOverlay`, and 60 Hz `PhysicsAuditor` across 21 `DriveBench` scenarios).
- **`v0.6.0` — Phase 5 (Next):** Smooth multiplayer (`UnreliableRemoteEvent` + `buffer` 20 Hz snapshots, `BulkMoveTo`, configurable `CollisionMode`).
- **`v0.7.0` — Phase 6:** Native IAS input, Audio API engine/tire audio, `PluginContext` SDK + official plugins.
- **`v1.0.0` — Phase 7:** Public V1 release (frozen public API, legacy `packages/achassis` removed, `.rbxm` / `.rbxl` artifacts).

See [docs/STATUS.md](./docs/STATUS.md) and [docs/roadmap/milestones.md](./docs/roadmap/milestones.md) for live progress.

---

## Quickstart

```powershell
# 1. Install pinned Roblox/Luau CLI tools (including Umbilical)
rokit install

# 2. Install the Umbilical Studio plugin (auto-reconnects with zero prompts)
umbilical plugin install
umbilical doctor

# 3. Run formatting, lint, strict type checks, and Lune physics tests
.\scripts\check.ps1

# 4. Sync the demo place into Roblox Studio
umbilical serve apps/demo-place/default.project.json
```

## Contributing & License

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) and [AGENTS.md](./AGENTS.md) before submitting PRs.
- Licensed under **MPL-2.0**. See [LICENSE](./LICENSE).
