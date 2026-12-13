---
name: spec
description: Research and write a source-backed spec in docs/specs/ before implementing a new physics model, a new subsystem or an architecture contract change in OpenChassis.
---

# Spec before code

Use for a new physics model, a new subsystem, or a change to an architecture contract (network format, vehicle rig, Plugin SDK).
Fixes, bounds and routine API use skip the spec but still cite their sources in the PR.
Never code formulas or APIs from memory.

## Steps
1. Read what exists: related ADRs (`docs/adr/`), `docs/physics/units-and-conventions.md`,
   existing specs in `docs/specs/`, and the code you will touch.
2. Verify every source:
   - Roblox APIs: the official Creator Documentation page of each API you use.
   - Vehicle dynamics: the equation from literature (spring-damper natural frequency, Pacejka,
     Kamm ellipse, Ackermann, ...). Record the exact source.
3. Copy `docs/specs/0000-template.md` to `docs/specs/<module>.md` and fill in:
   sources, exact SI formulas, axes (`-Z` forward, `+X` right, `+Y` up), edge cases
   (rest at 0 km/h, slopes, 20 / 60 / 120 / 240 Hz fixed steps) and the DriveBench scenarios that prove it.
4. Link the new spec (and any new ADR) in `docs/index.md`; the docs site has no auto-sidebar.
   Open the PR with the spec. A reviewer other than the author checks physics and architecture
   specs before implementation; a small bound or guard found while testing may ship with its
   spec update in the same PR.
5. Implement strictly to the spec, then run skill `verify`. Mark the spec `Status: Verified`.

## Invariants to keep (details in the ADRs)
- Suspension (ADR-0002): Shapecast contact, energy-capped damping, tuning by natural frequency (Hz)
  and damping ratio. Since v0.5.3 forces go through continuous per-corner `VectorForce` actuators
  (suspension, tire, aero), not `ApplyImpulseAtPosition` as the ADR first described.
- Tires (ADR-0003): simplified Pacejka (B, C, D, E), combined slip, load sensitivity,
  smooth low-speed transition, per-wheel inertia inside the fixed-timestep loop.
- Multiplayer and SDK (ADR-0004): 20 Hz `UnreliableRemoteEvent` + `buffer` snapshots,
  100 ms interpolation via `BulkMoveTo`; plugins only through `PluginContext`.
