# OpenChassis Documentation

Welcome to the **OpenChassis** engineering vault and public documentation (`OpenDriveLabs/OpenChassis`).

This directory is designed to work simultaneously as:
- A versioned **Obsidian Vault** for contributors, benchmarks, and engineering memory (`docs/`).
- The source for the **GitHub Pages** site (VitePress).

## Navigation

- [Live Status Dashboard](./STATUS.md)
- [Versioned Roadmap (v0.1.0 -> v1.0.0)](./roadmap/milestones.md)
- [Technical Specs Template (Research Before Code)](./specs/0000-template.md)
- [Architecture Overview](./architecture/overview.md)
- [Units & Conventions](./physics/units-and-conventions.md)
- [Performance Benchmarks & Budgets](./benchmarks/README.md)
- [Engineering Learnings](./learnings/README.md)

## Technical Specifications

- [Spec Template (Research Before Code)](./specs/0000-template.md)
- [Test, Profiler & Proving Ground Foundation](./specs/test-and-perf-foundation.md)
- [Phase 1 — Clean Car via Umbilical](./specs/phase1-clean-car.md)
- [Phase 2 — Basic Shapecast Suspension](./specs/shapecast-suspension.md)
- [Phase 3 — Basic Tires, Steering & Powertrain](./specs/basic-tires-powertrain.md)
- [Phase 4 — Simcade Physics Depth](./specs/simcade-physics-depth.md)
- [Hotfix v0.5.1 — Collision Hull, Stability & PhysicsAuditor](./specs/collision-stability-auditor.md)
- [Phase 5 — Smooth Multiplayer Replication](./specs/smooth-multiplayer.md)
- [Phase 6 — Native IAS, Audio API & PluginContext SDK](./specs/ias-audio-plugin-sdk.md)

## Architecture Decision Records (ADRs)

- [0000 - ADR Template](./adr/0000-template.md)
- [0001 - License & A-Chassis 1.7.2 Living Baseline Architecture](./adr/0001-license-and-clean-architecture.md)
- [0002 - Shapecast Suspension & FPS-Invariant Simulation](./adr/0002-shapecast-suspension-and-fps-invariance.md)
- [0003 - Pacejka Tire Model & Wheel Rotational Dynamics](./adr/0003-pacejka-tire-model-and-wheel-dynamics.md)
- [0004 - Snapshot Replication & Controlled-Hook Plugin SDK](./adr/0004-snapshot-replication-and-plugin-sdk.md)
- [0005 - Clean Layered + DOD + Single-Entrypoint Micro-Modules](./adr/0005-clean-layered-dod-architecture.md)
