---
name: spec
description: Write a concise, source-backed technical specification in docs/specs/ before implementing a new physics model, subsystem, or architecture contract change in OpenChassis.
---

# Spec Before Code

Use for a new physics model, new subsystem, or breaking contract change (network codec, vehicle rig, Plugin SDK).
Bug fixes, bounds, tooling, and docs skip the spec and go straight to a PR with tests and cited sources.

## Steps
1. Read relevant context:
   - Existing ADRs in `docs/adr/`
   - Units & conventions in `docs/physics/units-and-conventions.md`
   - Audited GTA VI physics research in `docs/research/README.md`
   - Current specs in `docs/specs/` and the target source files
2. Verify every external claim:
   - Official Roblox Creator Documentation for engine APIs.
   - Peer-reviewed / reference equations from `docs/research/` (Magic Formula 6.1, Pacejka, Brush, load transfer, suspension kinematics, etc.).
3. Copy `docs/specs/0000-template.md` to `docs/specs/<module>.md` and specify:
   - Verified sources and confidence badges (`[VERIFIED]`, `[CALCULATION]`, `[ESTIMATE]`, `[UNVERIFIED]`).
   - Exact SI equations and axes (`-Z` forward, `+X` right, `+Y` up).
   - Edge cases: `0 km/h` rest, steep slopes, `20 / 60 / 120 / 240 Hz` fixed-step invariance, extreme `dt`.
   - Headless Lune + `BugHunterTests` and DriveBench scenarios proving correctness.
4. Link the new spec (and ADR if applicable) in `docs/index.md`.
5. Implement strictly to the spec, run skill `verify` and skill `bug-hunter`, then mark the spec `Status: Verified`.
