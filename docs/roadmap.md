# OpenChassis Master Roadmap (Simcade → Next-Gen GTA VI Physics)

Single source of truth for project status, release channels, and the phase-by-phase engineering plan built on our audited vehicle-physics research corpus ([docs/research/README.md](./research/README.md)) and [ADR-0007](./adr/0007-nextgen-gta6-physics-architecture.md).

_Last updated: 2026-12-19._

---

## Current Status — v0.9.0-beta.1 Ready to Publish

| Milestone | Scope | State |
|---|---|---|
| **AAA Repo & Tooling Overhaul** | Antigravity-native `.agents/` single source of truth, extended SemVer 2.0 multi-channel releases (`canary` → `alpha` → `beta` → `rc` → `stable`), zero-Python `check.ps1`, autonomous `bug-hunt.ps1`, plug-and-play `OpenChassis-Kit.rbxm`, clean `OpenChassis-Demo.rbxl`, Umbilical `0.7.1`, Cloud Place (`OpenChassis Test`) workflow | Implemented & verified |
| **GTA VI Physics Research Base** | Full 59-file English audited v3 research corpus + validated Magic Formula 6.1 and quarter-car JS scripts in `docs/research/` | Implemented & verified |
| **Standalone Ignition Plugin & v1.0 Guides** | `packages/plugins/ignition` (`OpenChassis-Ignition.rbxm`, [#55](https://github.com/OpenDriveLabs/OpenChassis/issues/55)), [Ignition Guide](./plugins/ignition.md), [Rigging & Tuning Guide](./guides/rigging-and-tuning.md) ([#58](https://github.com/OpenDriveLabs/OpenChassis/issues/58)), [Plugin SDK Guide](./guides/plugin-sdk.md) ([#57](https://github.com/OpenDriveLabs/OpenChassis/issues/57)) | Implemented & verified |
| **13 Next-Gen Pure-SI Physics Modules + Client Rigs** | `MagicFormula61`, `TireRelaxation`, `SuspensionKinematics`, `TireDeformation`, `TireEnveloping`, `TireThermal`, `TireCatalog`, `TireFeedback`, `Aerodynamics`, `InertiaBallast`, `Differential`, `BrakeThermals`, `SteeringAssist`, plus `TireDeformRig` and `TireVfxRig` ([ADR-0007](./adr/0007-nextgen-gta6-physics-architecture.md)) | Implemented & verified in Lune |
| **Deformable 245/40 R18 PBR Tire Asset** | 38-bone SkinnedMesh `.glb` (2,496 tris, 1,403 verts), 4× `1024×1024` PBR maps, deterministic generator (`tools/tire-generator/GenerateDeformableTire.ps1`), and [Deformable Tire Asset Guide](./guides/deformable-tire-asset.md) | Implemented & verified |
| **v0.9.0-beta.1 Publication** | Cut first multi-channel Beta with all 5 release artifacts + `SHA256SUMS.txt` | Ready to publish |

---

## v1.0.0 — Production Simcade Platform & Plug-and-Play Kit (`beta` → `rc` → `stable`)

1. **v0.9.0-beta.1 (Ready)** — Publish first multi-channel Beta with `OpenChassis-Kit.rbxm`, `OpenChassis.rbxm`, `OpenChassis-TelemetryDashboard.rbxm`, `OpenChassis-Ignition.rbxm`, and clean `OpenChassis-Demo.rbxl`, plus the verified Next-Gen pure-SI physics library and deformable tire asset.
2. **v0.9.x** — Launch/shift invariance at 20 Hz ([#66](https://github.com/OpenDriveLabs/OpenChassis/issues/66)) and two-client handoff test ([#56](https://github.com/OpenDriveLabs/OpenChassis/issues/56)).
3. **v1.0.0-rc.1** — Clean-place install validation from release artifacts only ([#59](https://github.com/OpenDriveLabs/OpenChassis/issues/59)) and Studio import of the deformable tire `.glb` into `OpenChassis Test`.
4. **v1.0.0 (Stable)** — 30-minute four-client multiplayer soak ([#60](https://github.com/OpenDriveLabs/OpenChassis/issues/60)) and production release ([#61](https://github.com/OpenDriveLabs/OpenChassis/issues/61)).

---

## v2.0.0 — Next-Gen GTA VI–Grade Physics Runtime Integration (`alpha` → `beta` → `rc` → `stable`)

All 13 pure-SI physics modules and both client visual rigs (`TireDeformRig`, `TireVfxRig`) are implemented, exported, and verified in Lune. The v2.0 milestones integrate them into the live Roblox driving loop without breaking v1.0 Simcade experiences ([ADR-0007](./adr/0007-nextgen-gta6-physics-architecture.md)):

### Phase 2.1 — Live Runtime Wiring of MF 6.1 & Implicit Wheel Relaxation (`v2.0.0-alpha.1`)
- Wire `MagicFormula61`, `TireRelaxation`, and `TireCatalog` into the live wheel solver behind a tune-level solver profile selector (`Simcade` vs `NextGen`).
- Validate slope hold (`< 5 cm / 30 s` on 30% grade) and zero low-speed oscillation inside DriveBench.

### Phase 2.2 — Live Enveloping, Thermal/Wear & Deformable Tire Rig (`v2.0.0-alpha.2`)
- Connect multi-sample `TireEnveloping`, 3-node `TireThermal` (hot pressure + aquaplaning), and `TireDeformation` (flat/puncture states) to `SuspensionRuntime` and `Client.TireDeformRig`.
- Ship the imported 245/40 R18 SkinnedMesh wheel assembly in the demo place.

### Phase 2.3 — Kinematics, Ballast, Aero, Driveline & Thermal Brakes (`v2.0.0-beta.1`)
- Wire `SuspensionKinematics` (Double Wishbone, MacPherson, Multi-Link, Solid Axle), `InertiaBallast`, `Aerodynamics`, `Differential` (Open / Torsen / Clutch LSD / Locked + AWD split), `BrakeThermals`, and `SteeringAssist` into the full vehicle controller.

### Phase 2.4 — `BindToSimulation`, Server Authority & Slip-Driven Audio/VFX (`v2.0.0-rc.1` → `v2.0.0`)
- Fixed-rate simulation via `BindToSimulation` and deterministic prediction/rollback study ([#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54), [docs/research/09-roblox-engine/03-networking-authority-and-replication.md](./research/09-roblox-engine/03-networking-authority-and-replication.md)).
- Drive Roblox Audio API tire layers, smoke, skidmarks, surface spray, and rim sparks live from `TireFeedback` + `Client.TireVfxRig`.

---

## Key Decisions & Constraints

- **Cloud Testing of Roblox Physics:** Open Cloud Luau Execution runs a non-simulating server (`RunService:IsRunning() == false`). All multi-rate physics determinism is proven headless in **Lune** (`check.ps1`, `bug-hunt.ps1`), while live geometry, assets, and *game feel* use the **Cloud Place (`OpenChassis Test`)** via **Umbilical 0.7.1 + Roblox Studio MCP**.
- **60 FPS Host Cap Rule:** No verification check may require a host rendering above 60 FPS; higher rates (120 / 240 / 360 Hz) are tested in Lune.
- **Release Distribution:** Plug-and-play modular kit (`OpenChassis-Kit.rbxm`) + pure library (`OpenChassis.rbxm`) + Telemetry plugin (`OpenChassis-TelemetryDashboard.rbxm`) + Ignition plugin (`OpenChassis-Ignition.rbxm`) + clean `OpenChassis-Demo.rbxl` + `SHA256SUMS.txt`.
