# OpenChassis

> **FPS-independent vehicle physics and plugin platform for Roblox — from Simcade to Next-Gen GTA VI dynamics.**

[![Release](https://img.shields.io/github/v/release/OpenDriveLabs/OpenChassis?label=stable&color=brightgreen)](https://github.com/OpenDriveLabs/OpenChassis/releases/latest)
[![Pre-release](https://img.shields.io/github/v/release/OpenDriveLabs/OpenChassis?include_prereleases&label=latest%20channel&color=orange)](https://github.com/OpenDriveLabs/OpenChassis/releases)
[![CI](https://github.com/OpenDriveLabs/OpenChassis/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/OpenDriveLabs/OpenChassis/actions/workflows/ci.yml)
[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](./LICENSE)
[![Luau: Strict + Native](https://img.shields.io/badge/Luau---!strict%20--!native-blueviolet.svg)](./.luaurc)

**OpenChassis** is an open-source vehicle physics engine maintained by **OpenDriveLabs**. It replaces per-vehicle script duplication and frame-rate-sensitive constraints with a centralized runtime, strict pure-SI Luau physics modules, binary snapshot replication, and a typed plugin SDK.

---

## Core Architecture

| Subsystem | Legacy Vehicle Kits | OpenChassis |
|---|---|---|
| **Timestep & Determinism** | Handling drifts across 20 / 60 / 240 FPS | Fixed-timestep accumulator with energy-capped impulses verified across **15–360 Hz** in Lune |
| **Suspension** | Native `SpringConstraint` jitter | **Shapecast + `VectorForce`**, asymmetric Bump/Rebound, Anti-Roll Bars, dynamic Camber & Ackermann, **Hz + Damping Ratio** tuning, plus pure-SI kinematics (`DoubleWishbone`, `MacPherson`, `MultiLink`, `SolidAxle`) |
| **Tire & Chassis Physics** | Simplified friction curves | Pacejka **Magic Formula 6.1** (`LFZO` + pressure sensitivity), implicit carcass relaxation, curb enveloping, 3-node thermal/wear + aquaplaning, tire deformation, ground-effect aero, 3D inertia ballast, differentials, thermal brakes, and speed-sensitive steering assist |
| **Multiplayer Replication** | Unsmoothed default `NetworkOwnership` | **20 Hz `UnreliableRemoteEvent` + 44-byte binary `buffer` snapshots**, 100 ms interpolation buffer up to **240 Hz** via `BulkMoveTo` |
| **Vehicle Rigging** | Duplicated scripts inside every car | **Zero scripts in cars** — centralized runtime via `CollectionService` tag `Vehicle` + `TuneId` ([Rigging & Tuning Guide](./docs/guides/rigging-and-tuning.md)) |
| **Input, Audio & Plugins** | Legacy `UserInputService` & `Sound` | Native **Input Action System (IAS)**, node-based **Roblox Audio API**, and typed **`PluginContext` SDK** ([SDK Guide](./docs/guides/plugin-sdk.md)) |
| **Verification** | Manual Studio testing | Single-command zero-Python gate (`check.ps1`), adversarial fuzz/invariant runner (`bug-hunt.ps1`), and headless Studio **DriveBench** (`drivebench.ps1`) |

---

## Install (Plug-and-Play Releases)

Download directly from [GitHub Releases](https://github.com/OpenDriveLabs/OpenChassis/releases). Step-by-step setup and Workspace checklist live in [docs/guides/installation.md](./docs/guides/installation.md):

| Artifact | Best For |
|---|---|
| **`OpenChassis-Kit.rbxm`** *(Recommended)* | Drag-and-drop modular kit grouped by Roblox service (`ReplicatedStorage`, `ServerScriptService`, `StarterPlayerScripts`, optional `DemoCar`) |
| **`OpenChassis.rbxm`** | Pure library (`Physics` + `Core`) for `ReplicatedStorage` or custom frameworks |
| **`OpenChassis-TelemetryDashboard.rbxm`** | Optional standalone live speed / RPM / gear telemetry HUD plugin ([guide](./docs/plugins/telemetry-dashboard.md)) |
| **`OpenChassis-Ignition.rbxm`** | Optional standalone ignition state machine (`Off` / `Accessory` / `Cranking` / `Running` / `Stalled`) with starter cranking and torque gating ([guide](./docs/plugins/ignition.md)) |
| **`OpenChassis-Demo.rbxl`** | Clean turnkey demo place (press Play immediately — zero internal test harnesses) |
| **`SHA256SUMS.txt`** | SHA-256 checksum manifest covering all 5 release artifacts |

### Release Channels & Versioning

OpenChassis uses extended SemVer 2.0: `v<GEN>.<MILESTONE>.<PATCH>[-<channel>.<seq>][+b<run>.<sha7>]` ([full specification](./docs/architecture/versioning.md)).

| Channel | Pattern | Stability |
|---|---|---|
| **Canary** | `vX.Y.Z-canary.YYYYMMDD.N` | Automated bleeding-edge builds from `main` |
| **Alpha** | `vX.Y.Z-alpha.N` | Experimental physics & Next-Gen prototypes |
| **Beta** | `vX.Y.Z-beta.N` | Feature-complete builds for community testing |
| **RC** | `vX.Y.Z-rc.N` | Release candidate freeze prior to stable |
| **Stable** | `vX.Y.Z` | Production-verified releases |

---

## Repository Layout

```text
OpenChassis/
├── packages/
│   ├── physics/        # Pure Luau SI modules (--!strict --!native --!optimize 2) + headless Lune tests
│   ├── core/           # Roblox runtime: Shapecast, Snapshot Net, IAS, Audio API, TireDeformRig, TireVfxRig, Plugin SDK
│   ├── kit/            # Clean plug-and-play bootstraps for OpenChassis-Kit.rbxm
│   └── plugins/        # Official standalone plugins (telemetry-dashboard, ignition)
├── apps/
│   └── demo-place/     # Umbilical demo place, 245/40 R18 deformable PBR tire .glb, release template & DriveBench
├── tools/
│   └── tire-generator/ # Deterministic generator for the 38-bone 245/40 R18 deformable SkinnedMesh tire
├── docs/
│   ├── architecture/   # Architecture overview & extended SemVer versioning spec
│   ├── guides/         # Installation, Rigging & Tuning, Plugin SDK & Deformable Tire Asset guides
│   ├── plugins/        # Standalone plugin install & configuration docs
│   ├── research/       # Audited 59-file GTA VI–grade vehicle physics research corpus & MF 6.1 validation scripts
│   ├── adr/            # Architecture Decision Records (ADR-0001 through ADR-0007)
│   ├── benchmarks/     # Budgets & baseline measurements
│   ├── learnings/      # Root-cause engineering notes
│   └── specs/          # Source-backed module specifications
├── .agents/            # Workspace engineering rules & task runbooks
└── scripts/            # Zero-Python automation (check, bug-hunt, drivebench, set-version, release-assets)
```

---

## Next-Gen Physics & Research Foundation

All 13 Next-Gen pure-SI physics modules (`MagicFormula61`, `TireRelaxation`, `SuspensionKinematics`, `TireDeformation`, `TireEnveloping`, `TireThermal`, `TireCatalog`, `TireFeedback`, `Aerodynamics`, `InertiaBallast`, `Differential`, `BrakeThermals`, `SteeringAssist`) and client visual rigs (`TireDeformRig`, `TireVfxRig`) are backed by our audited 59-file research corpus in [docs/research/README.md](./docs/research/README.md), documented in [ADR-0007](./docs/adr/0007-nextgen-gta6-physics-architecture.md), and paired with a TOS-safe 38-bone deformable 245/40 R18 PBR tire asset ([Deformable Tire Asset Guide](./docs/guides/deformable-tire-asset.md)). See [docs/roadmap.md](./docs/roadmap.md) for the v1.0 → v2.0 integration schedule.

---

## Developer Quickstart

```powershell
# 1. Install pinned Roblox/Luau toolchain (zero Python required)
rokit install

# 2. Install the Umbilical 0.7.1 Studio plugin and verify health
umbilical plugin install
umbilical doctor

# 3. Fast inner-loop gate (~2s) / Full gate + build all 5 release artifacts
.\scripts\check.ps1 -Fast
.\scripts\check.ps1

# 4. Run Bug Hunter (adversarial stress/fuzz + static invariant scan)
.\scripts\bug-hunt.ps1

# 5. Live-sync into Roblox Studio (Cloud Place: "OpenChassis Test")
umbilical serve apps/demo-place/default.project.json

# 6. Headless Studio smoke (~35s) or full DriveBench suite (~3 min)
.\scripts\drivebench.ps1 -Quick
.\scripts\drivebench.ps1
```

## Contributing & License

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) and [AGENTS.md](./AGENTS.md) before opening a pull request.
- Licensed under **MPL-2.0** — see [LICENSE](./LICENSE).
- Originated as a clean-architecture rewrite of [A-Chassis 1.7.2](https://github.com/lisphm/A-Chassis) (MPL-2.0); baseline preserved at tag `achassis-baseline`.
