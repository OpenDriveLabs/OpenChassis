# OpenChassis Documentation

Welcome to the **OpenChassis** engineering vault and public documentation (`OpenDriveLabs/OpenChassis`).

This directory works simultaneously as:
- A versioned **Obsidian Vault** for contributors, benchmarks, specs, and research (`docs/`).
- The source for the **GitHub Pages** site (VitePress).

## Navigation

- [Changelog](https://github.com/OpenDriveLabs/OpenChassis/blob/main/CHANGELOG.md)
- [Master Roadmap (v1.0 → v2.0 GTA VI Physics)](./roadmap.md) · [GitHub Milestones](https://github.com/OpenDriveLabs/OpenChassis/milestones)
- [Installation & Plug-and-Play Setup Guide](./guides/installation.md)
- [Vehicle Rigging & Tuning Guide](./guides/rigging-and-tuning.md)
- [Plugin SDK Developer Guide](./guides/plugin-sdk.md)
- [Deformable 245/40 R18 Street Tire Asset Guide](./guides/deformable-tire-asset.md)
- [Versioning & Multi-Channel Release Spec](./architecture/versioning.md)
- [Architecture Overview](./architecture/overview.md)
- [Units & Conventions](./physics/units-and-conventions.md)
- [GTA VI Vehicle Physics Research Base (Audited v3)](./research/README.md)
- [Performance Benchmarks & Budgets](./benchmarks/README.md)
- [Engineering Learnings](./learnings/README.md)
- [Telemetry Dashboard plugin (install & remove)](./plugins/telemetry-dashboard.md)
- [Ignition plugin (install, states & torque gating)](./plugins/ignition.md)

## Technical Specifications

- [Spec Template (Research Before Code)](./specs/0000-template.md)
- [Test, Profiler & Proving Ground Foundation](./specs/test-and-perf-foundation.md)
- [Fixed-rate vehicle simulator](./specs/vehicle-sim.md)
- [v0.2.0 — Clean Car via Umbilical](./specs/phase1-clean-car.md)
- [v0.3.0 — Shapecast Suspension](./specs/shapecast-suspension.md)
- [v0.4.0 — Tires, Steering & Powertrain](./specs/basic-tires-powertrain.md)
- [v0.5.0 — Simcade Physics Depth](./specs/simcade-physics-depth.md)
- [v0.5.1 — Collision Hull, Stability & PhysicsAuditor](./specs/collision-stability-auditor.md)
- [v0.6.0 — Smooth Multiplayer Replication](./specs/smooth-multiplayer.md)
- [v0.7.0 — Native IAS, Audio API & PluginContext SDK](./specs/ias-audio-plugin-sdk.md)
- [v0.8.0 — Standalone Telemetry Dashboard Plugin](./specs/telemetry-dashboard-plugin.md)
- [v0.8.2 — Rate-Consistent Wheel & Chassis Tire Coupling](./specs/tire-wheel-coupling.md)
- [v0.8.1 — Wheel Contact Classification & Support-Face Edge Force](./specs/wheel-contact-edge-force.md)

## Architecture Decision Records (ADRs)

- [0000 - ADR Template](./adr/0000-template.md)
- [0001 - License & A-Chassis 1.7.2 Living Baseline Architecture](./adr/0001-license-and-clean-architecture.md)
- [0002 - Shapecast Suspension & FPS-Invariant Simulation](./adr/0002-shapecast-suspension-and-fps-invariance.md)
- [0003 - Pacejka Tire Model & Wheel Rotational Dynamics](./adr/0003-pacejka-tire-model-and-wheel-dynamics.md)
- [0004 - Snapshot Replication & Controlled-Hook Plugin SDK](./adr/0004-snapshot-replication-and-plugin-sdk.md)
- [0005 - Clean Layered + DOD + Single-Entrypoint Micro-Modules](./adr/0005-clean-layered-dod-architecture.md)
- [0006 - Backward Euler Wheel–Tire Coupling](./adr/0006-backward-euler-wheel-tire-coupling.md)
- [0007 - Next-Gen GTA VI–Grade Physics Architecture (v2.0)](./adr/0007-nextgen-gta6-physics-architecture.md)
- [0008 - Roblox Server Authority Evaluation & v2.x Migration Path](./adr/0008-server-authority-evaluation.md)
