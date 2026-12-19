# OpenChassis Master Roadmap (v1.0.0 Stable → v2.x)

Single source of truth for project status, release channels, and the engineering roadmap built on our audited vehicle-physics research corpus ([docs/research/README.md](./research/README.md)), [ADR-0007](./adr/0007-nextgen-gta6-physics-architecture.md), and [ADR-0008](./adr/0008-server-authority-evaluation.md).

_Last updated: 2026-12-19._

---

## Current Status — v1.0.0 Stable

| Milestone | Scope | State |
|---|---|---|
| **AAA Repo & Tooling Overhaul** | Antigravity-native `.agents/` single source of truth, extended SemVer 2.0 multi-channel releases (`canary` → `alpha` → `beta` → `rc` → `stable`), zero-Python `check.ps1`, autonomous `bug-hunt.ps1`, plug-and-play `OpenChassis-Kit.rbxm`, clean `OpenChassis-Demo.rbxl`, Umbilical `0.7.1`, Cloud Place (`OpenChassis Test`) workflow | Shipped in `v1.0.0` |
| **GTA VI Physics Research Base** | Full 59-file English audited v3 research corpus + validated Magic Formula 6.1 and quarter-car JS scripts in `docs/research/` | Shipped in `v1.0.0` |
| **Live 13-Module Next-Gen GTA VI Runtime & Presets** | `NextGenCornerStep`, `NextGenVisualBridge`, and `NextGenPresets` wired live into `DriveSession` and `VehicleDriveController` with out-of-the-box `Default`, `SedanGT`, `SportsGT`, and `OffRoad4x4` profiles in `Tunes` ([ADR-0007](./adr/0007-nextgen-gta6-physics-architecture.md)) | Shipped in `v1.0.0` |
| **20 / 60 / 120 / 240 Hz Launch & Brake Invariance (#66)** | Deep-slip hyperbolic recovery in `Assists`, internal `1/120 s` time-averaged substepping + exponential recovery in `Powertrain`, and DCT upshift RPM sync in `PowertrainShift` — **0 `[XFAIL]`** across all 148 Lune tests | Shipped in `v1.0.0` |
| **Multiplayer Handoff, 30-Min Soak & Server Authority ADR** | 2-client Ignition + Powertrain + `SnapshotCodec` handoff parity ([#56](https://github.com/OpenDriveLabs/OpenChassis/issues/56)), 30-minute 4-client loss/OOO/jitter soak ([#60](https://github.com/OpenDriveLabs/OpenChassis/issues/60)), and [ADR-0008](./adr/0008-server-authority-evaluation.md) ([#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54)) | Shipped in `v1.0.0` |
| **Standalone Plugins & Starter Template** | `OpenChassis-TelemetryDashboard.rbxm`, `OpenChassis-Ignition.rbxm` ([#55](https://github.com/OpenDriveLabs/OpenChassis/issues/55)), forkable `packages/plugins/starter-template` ([#62](https://github.com/OpenDriveLabs/OpenChassis/issues/62)), and guides for [installation](./guides/installation.md), [rigging & tuning](./guides/rigging-and-tuning.md) ([#58](https://github.com/OpenDriveLabs/OpenChassis/issues/58)), and the [Plugin SDK](./guides/plugin-sdk.md) ([#57](https://github.com/OpenDriveLabs/OpenChassis/issues/57)) | Shipped in `v1.0.0` |
| **Deformable 245/40 R18 PBR Tire Asset** | 38-bone SkinnedMesh `.glb` (2,496 tris, 1,403 verts), 4× `1024×1024` PBR maps, deterministic generator (`tools/tire-generator/GenerateDeformableTire.ps1`), and [Deformable Tire Asset Guide](./guides/deformable-tire-asset.md) | Shipped in `v1.0.0` |
| **v1.0.0 Stable Verification** | 148/148 Lune tests (**0 `[XFAIL]`**), 30/30 headless Studio DriveBench scenarios, 6/6 Dashboard Plugin DriveBench, all 5 release artifacts + `SHA256SUMS.txt` + `starter-template` build check ([#61](https://github.com/OpenDriveLabs/OpenChassis/issues/61)) | Shipped in `v1.0.0` |

---

## v1.0.0 — Production Platform & Live Next-Gen Runtime (Complete)

- **Core Platform:** Zero-script centralized vehicle runtime (`CollectionService` tag `Vehicle` + `TuneId`), plug-and-play `OpenChassis-Kit.rbxm`, pure library `OpenChassis.rbxm`, standalone `OpenChassis-TelemetryDashboard.rbxm` and `OpenChassis-Ignition.rbxm`, clean turnkey `OpenChassis-Demo.rbxl`, and `SHA256SUMS.txt`.
- **Live Next-Gen Physics:** All 13 pure-SI modules (`MagicFormula61`, `TireRelaxation`, `SuspensionKinematics`, `TireDeformation`, `TireEnveloping`, `TireThermal`, `TireCatalog`, `TireFeedback`, `Aerodynamics`, `InertiaBallast`, `Differential`, `BrakeThermals`, `SteeringAssist`) wired live into `DriveSession` via `NextGenCornerStep` and `NextGenVisualBridge` (`TireDeformRig` + `TireVfxRig`), with `Default`, `SedanGT`, `SportsGT`, and `OffRoad4x4` tune profiles registered out of the box.
- **Determinism & Multiplayer:** Zero `[XFAIL]` across `20 / 60 / 120 / 240 Hz`, 2-client Ignition + Powertrain handoff parity, and 30-minute 4-client multiplayer soak under packet loss, out-of-order delivery, and latency jitter.

---

## v2.x — Opt-In Server Authority & Next-Wave Extensions

Per [ADR-0008](./adr/0008-server-authority-evaluation.md), `v1.0.0` retains Client Network Ownership + `20 Hz` Binary Snapshot Replication ([ADR-0004](./adr/0004-snapshot-replication-and-plugin-sdk.md)) as the zero-rubber-banding stable default. Future `v2.x` milestones build cleanly on top of the `v1.0.0` pure-SI runtime:

- **Opt-In Server Authority Adapter (`v2.0`):** `RunService:BindToSimulation` fixed-rate step adapter, `#Weight` vs. per-wheel `Attachment` attribute partitioning within Roblox's 64-attribute budget, single net `VectorForce`/`Torque` chassis actuator, and deterministic `onSimulationStep` plugin hook split ([ADR-0008](./adr/0008-server-authority-evaluation.md)).
- **Turnkey Deformable Wheel Showcase (`v2.x`):** Ship an in-place Studio-imported 38-bone 245/40 R18 SkinnedMesh vehicle variant alongside the existing rigid-wheel `DemoCar`.
- **Expanded Vehicle Classes (`v2.x`):** Articulated trailers, motorcycles, and tracked vehicles built on the same pure-SI core and `PluginContext` SDK.

---

## Key Decisions & Constraints

- **Cloud Testing of Roblox Physics:** Open Cloud Luau Execution runs a non-simulating server (`RunService:IsRunning() == false`). All multi-rate physics determinism is proven headless in **Lune** (`check.ps1`, `bug-hunt.ps1`), while live geometry, assets, and *game feel* use the **Cloud Place (`OpenChassis Test`)** via **Umbilical 0.7.1 + Roblox Studio MCP**.
- **60 FPS Host Cap Rule:** No verification check may require a host rendering above 60 FPS; higher rates (120 / 240 / 360 Hz) are tested in Lune.
- **Release Distribution:** Plug-and-play modular kit (`OpenChassis-Kit.rbxm`) + pure library (`OpenChassis.rbxm`) + Telemetry plugin (`OpenChassis-TelemetryDashboard.rbxm`) + Ignition plugin (`OpenChassis-Ignition.rbxm`) + clean `OpenChassis-Demo.rbxl` + `SHA256SUMS.txt`.
