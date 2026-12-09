# Phase 5: Smooth Multiplayer Replication (`v0.6.0`)

- **Status:** Implemented
- **Owner:** OpenDriveLabs
- **Related ADR:** `docs/adr/0004-snapshot-replication-and-plugin-sdk.md`

## 1. Overview
Default Roblox `NetworkOwnership` physics replication throttles packet cadence and introduces frame-rate jitter when remote players drive near local clients. OpenChassis Phase 5 bypasses default character-style vehicle streaming jitter with a custom `20 Hz` `UnreliableRemoteEvent` pipeline backed by compact binary `buffer` snapshots (`44 bytes` per packet, `7.04 Kbps` per vehicle), a `100 ms` playback interpolation buffer (`lerp` + shortest-path `slerp` + capped `150 ms` velocity extrapolation), and batched `PreRender` visual updates via `Workspace:BulkMoveTo`.

## 2. Wire Protocol (`SnapshotCodec`)
Every packet is fixed at **44 bytes** (`7.04 Kbps` at `20 Hz`, well within the `32.0 Kbps` profiler budget):

| Offset | Type | Field | Precision / Range |
|---|---|---|---|
| `0..1` | `u16` | `netId` | `1..65535` assigned by server |
| `2..9` | `f64` | `serverTime` | `Workspace:GetServerTimeNow()` seconds |
| `10..21` | `3 x f32` | `px, py, pz` | World position (studs) |
| `22..29` | `4 x i16` | `qx, qy, qz, qw` | Normalized unit quaternion (`x 32767`) |
| `30..35` | `3 x i16` | `vx, vy, vz` | Linear velocity (`0.05` studs/s step, `±1638.35` studs/s) |
| `36..37` | `i16` | `steerRad` | Center steer angle (`0.0001` rad step) |
| `38..39` | `i16` | `wheelOmegaRadSec` | Average wheel angular velocity (`0.02` rad/s step) |
| `40..43` | `4 x u8` | `travel0..3` | Normalized suspension travel ratio `[0..1] -> [0..255]` |

## 3. Server & Client Runtime
- **Server (`NetworkRelay.luau`):** Registers `ReplicatedStorage.OpenChassis.Remotes.VehicleSnapshot` (`UnreliableRemoteEvent`), assigns `OpenChassisNetId` (`1..65535`) and default `CollisionMode = "KinematicSolid"`, validates buffer size (`44 bytes`), occupant identity, timestamp bounds (`±2.0 s`), and `>= 0.035 s` rate-limit before forwarding to non-owning clients.
- **Local Driver (`DriveSession.luau`):** Encodes `#Weight` CFrame + velocity + steering + wheel omega + corner suspension travel ratios at `20 Hz` into a preallocated `44-byte` buffer.
- **Remote Observers (`RemoteReplicator.luau`):** Decodes snapshots into an 8-slot zero-allocation ring buffer (`SnapshotBuffer.luau`) with `100 ms` delay and `150 ms` max extrapolation, updates `#Weight` CFrames in batch via `Workspace:BulkMoveTo(..., Enum.BulkMoveMode.FireCFrameChanged)`, drives remote wheel `Motor6D.C0` transforms smoothly up to 240 Hz, enforces `"None"` vs `"KinematicSolid"` `#CollisionHull.CanCollide`, and profiles under `RemoteVehicleStep` (`p95 <= 0.05 ms`).

## 4. Verification Plan
1. **Lune Unit & Fuzz Tests (`MultiplayerTests.luau`):** 44-byte round-trip fuzz (`1,000` samples), malformed/NaN clamping, antipodal quaternion shortest-path `slerp`, `100 ms` delayed interpolation, out-of-order rejection, `150 ms` capped extrapolation, and 5,000-iteration hot-path performance (`p95 <= 0.05 ms`, `<= 128 KB` GC).
2. **Studio Headless Proving Ground (`DriveBench`):** `Phase5MultiplayerCheck` verifies remote existence, valid `OpenChassisNetId`, codec round-trip, `CollisionMode` toggling, and `RemoteVehicleStep` profiler compliance alongside all 22 existing scenarios.
