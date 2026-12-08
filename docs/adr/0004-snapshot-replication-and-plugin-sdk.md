# ADR-0004: Snapshot Replication, Native Input/Audio & Plugin SDK

- **Status:** Accepted
- **Date:** 2026-12-07
- **Deciders:** OpenDriveLabs

## Context
Default Roblox `NetworkOwnership` physics replication suffers from bandwidth throttling and uneven packet arrival, making other players' cars stutter or rubber-band even when the local driver feels smooth. Meanwhile, legacy chassis plugins spawn duplicate `RemoteEvent`, `UserInputService`, and `Sound` objects per car, creating conflict and clutter.

## Decision
1. **Custom Snapshot Replication:**
   - Local vehicle owner streams compact binary `buffer` snapshots over `UnreliableRemoteEvent` at **20 Hz**, stamped with `workspace:GetServerTimeNow()`.
   - Payload packs position, compressed orientation quaternion, linear/angular velocity, steering angle, wheel spin/RPM, and per-wheel suspension compression (~30–50 bytes/packet).
   - Non-owning clients maintain a **~100 ms playback buffer**, interpolating (`lerp`/`slerp`) in `PreRender` (smooth up to 240 Hz) with velocity extrapolation on dropped packets, updating visual assemblies in batch via `workspace:BulkMoveTo`.
   - Remote car collision is configurable via `CollisionMode = "None" | "KinematicSolid"`.
2. **Native Roblox APIs:**
   - **Input:** Adopt Roblox's **Input Action System (IAS)** (`InputContext`, `InputAction`, `InputBinding`) for unified keyboard, gamepad, mobile, and runtime rebinding.
   - **Audio:** Adopt Roblox's modern **Audio API** (`AudioPlayer`, `AudioEmitter`, `Wire`) with centralized channel routing.
3. **Controlled-Hook Plugin SDK:**
   - Plugins declare `minCoreVersion` validated against `Version.luau` at registration.
   - Plugins receive a typed `PluginContext` (`input`, `audio`, `network`, `telemetry` read-only snapshot, `hooks` for validated modifiers like `torqueMultiplier`, `brakeBias`, `rideHeightOffset`, `extraForce`, and `cleanup` lifetime scope).

## Consequences
### Positive
- Silky-smooth multiplayer vehicle visuals even at 120–240 Hz with minimal network bandwidth.
- Zero remote/sound/input sprawl across plugins.

### Negative / Trade-offs
- Custom interpolation requires server-time synchronization and `CollisionMode` trade-offs for car-to-car ramming.

### Compliance & Verification
- Buffer codec round-trip and clamping tests in `packages/core` / Lune; multiplayer & Studio playtest checks via official Studio MCP.
