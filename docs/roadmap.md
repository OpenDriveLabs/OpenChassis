# Roadmap and status

The single place to see where OpenChassis is, what comes next and what is blocked.
Agents update this page in the same PR that changes the status. Detail lives in the linked
issues; history lives in [CHANGELOG.md](https://github.com/OpenDriveLabs/OpenChassis/blob/main/CHANGELOG.md).

_Last updated: 2026-12-13._

## Now

| Item | Owner | State |
|---|---|---|
| Release v0.8.1: frame-rate independent tire forces (fix [#51](https://github.com/OpenDriveLabs/OpenChassis/pull/51), release PR [#27](https://github.com/OpenDriveLabs/OpenChassis/pull/27)) | maintainer | Waiting for the 5-minute guided Studio check, then the release PR is merged |
| [Full-vehicle simulator in Lune](./specs/vehicle-sim.md) ([#53](https://github.com/OpenDriveLabs/OpenChassis/issues/53)) | agents | Four-rate CI enforces [grade hold](https://github.com/OpenDriveLabs/OpenChassis/issues/65) and tracks [launch and brake entry](https://github.com/OpenDriveLabs/OpenChassis/issues/66) |

## Next

1. **v0.9.0 — ignition plugin.** [#55](https://github.com/OpenDriveLabs/OpenChassis/issues/55),
   [#56](https://github.com/OpenDriveLabs/OpenChassis/issues/56), and the simulator
   [#53](https://github.com/OpenDriveLabs/OpenChassis/issues/53).
2. **v1.0.0-rc.1 — documented contracts and guides.**
   [#57](https://github.com/OpenDriveLabs/OpenChassis/issues/57),
   [#58](https://github.com/OpenDriveLabs/OpenChassis/issues/58),
   [#59](https://github.com/OpenDriveLabs/OpenChassis/issues/59).
3. **v1.0.0 — stable release.** [#60](https://github.com/OpenDriveLabs/OpenChassis/issues/60),
   [#61](https://github.com/OpenDriveLabs/OpenChassis/issues/61).

## Later

- **v1.1.0 — plugin authoring.** [#62](https://github.com/OpenDriveLabs/OpenChassis/issues/62).
- **Server Authority study** ([#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54)): findings and an
  ADR proposal before any runtime change.
- Candidates without a version: tire temperature and wear, solid axles and 6x6+, active suspension.

## Blocked or decided

- **Cloud testing of Roblox physics: not possible.** Open Cloud Luau Execution runs a server
  that does not simulate (probe on 2026-12-13: parts do not move, `RunService:IsRunning()` is
  false, `WorldRoot:StepPhysics` needs the plugin capability). Behaviour at any frame rate is
  tested in Lune at fixed timesteps instead ([#53](https://github.com/OpenDriveLabs/OpenChassis/issues/53)).
- **No check may need a host above 60 FPS** (2026-12-13). Higher rates are covered by
  fixed-step Lune tests.

## How work flows

See [AGENTS.md](https://github.com/OpenDriveLabs/OpenChassis/blob/main/AGENTS.md): agents open, review and
merge PRs on their own once CI passes, the required DriveBench passed and another agent approved; the maintainer only does the guided check before a release.
