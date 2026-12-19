# Ignition plugin

`OpenChassis-Ignition.rbxm` is an official standalone plugin that adds an ignition state machine
(`Off`, `Accessory`, `Cranking`, `Running`, `Stalled`) with starter crank duration, starter
cooldown, battery drain/recharge, low-RPM stall detection, and drive-torque gating. It registers
exclusively through `PluginContext` and declares `minCoreVersion = "0.8.0"` (also stored in the
`MinCoreVersion` attribute of the package folder).

Build the standalone `.rbxm` artifact from `packages/plugins/ignition` with:

```powershell
umbilical build packages/plugins/ignition/default.project.json -o OpenChassis-Ignition.rbxm
```

## Install (Roblox Studio)

Prerequisite: the place already contains OpenChassis at `ReplicatedStorage.OpenChassis` (`Core`
and `Physics` inside, Core `>= 0.8.0`) and a tagged vehicle.

1. Build or download `OpenChassis-Ignition.rbxm`.
2. In Studio, open the **Explorer**, right-click **StarterPlayer > StarterPlayerScripts** and
   choose **Insert from File...**, then pick the `.rbxm`. A folder `OpenChassisIgnition` appears.
3. Press **Play** and sit in a vehicle. The vehicle enters `Off` with drive torque gated until you
   crank and start the engine.

The same file works in any other place without editing OpenChassis Core. (`StarterGui` also works;
any client-side container that runs `LocalScript`s is supported.)

## Controls

Controls are registered as Roblox Input Action System (`InputAction`) bindings through
`PluginContext.input.addAction` and can be rebound at runtime with `PluginContext.input.rebind`.

| Action | Default Key | Behavior |
|---|---|---|
| `IgnitionToggle` | `F` | Hold from `Off`, `Accessory`, or `Stalled` for `0.8 s` to crank and start; press while `Running` to shut off (`Off`). |
| `IgnitionAccessory` | `G` | Press to toggle `Off` <-> `Accessory`, or shut down from `Running` / `Stalled` into `Accessory`. |

### Plugin Bus Channels

The plugin uses `PluginContext.network` (never its own `RemoteEvent`s) to cooperate with other
plugins on the same vehicle:

- **`ignition.state`** (published on mount and on every phase transition):
  `{ vehicleId, phase, previousPhase, torqueMultiplier, battery, cooldownRemainingSec, lastFault }`
- **`ignition.command`** (optional inbound commands):
  `{ command = "toggle" | "accessory" | "stall" }`

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Off
    Off --> Accessory : IgnitionAccessory (G)
    Accessory --> Off : IgnitionAccessory (G) or Battery 0%
    Off --> Cranking : Hold IgnitionToggle (F)
    Accessory --> Cranking : Hold IgnitionToggle (F)
    Stalled --> Cranking : Hold IgnitionToggle (F)
    Cranking --> Running : Held >= 0.8 s
    Cranking --> Off : Released early (from Off) / Cooldown
    Cranking --> Accessory : Released early (from Accessory) / Cooldown
    Cranking --> Stalled : Released early (from Stalled) / Cooldown
    Running --> Off : IgnitionToggle (F)
    Running --> Accessory : IgnitionAccessory (G)
    Running --> Stalled : RPM < 350 for 0.45 s or stall command
    Stalled --> Off : toggle command
    Stalled --> Accessory : IgnitionAccessory (G)
```

### Torque Gating & Defaults

- While the phase is not `Running`, the plugin multiplies `PhysicsModifiers.torqueMultiplier` by
  `0` (subject to the active Core's modifier clamp range); when `Running`, it multiplies by `1` so
  other plugins (such as Nitrous Boost) compose normally.
- Releasing `IgnitionToggle` before `crankDurationSec` completes aborts the crank back to the
  previous phase and activates a starter cooldown (`1.5 s`).
- Holding `IgnitionToggle` while shutting down from `Running` requires releasing the key before
  re-cranking, preventing accidental immediate restarts.

| Parameter | Default | Meaning |
|---|---|---|
| `crankDurationSec` | `0.8 s` | Continuous starter hold time required to reach `Running` |
| `starterCooldownSec` | `1.5 s` | Lockout duration after an aborted, low-battery, or overheated crank |
| `maxCrankTimeSec` | `4.0 s` | Starter thermal cutoff for continuous cranking |
| `batteryDrainPerSec` | `0.12 / s` | Battery charge fraction drained per second while `Cranking` |
| `batteryRechargePerSec` | `0.08 / s` | Alternator recharge rate while `Running` |
| `accessoryDrainPerSec` | `0.002 / s` | Mild electrical drain while in `Accessory` |
| `minCrankBattery` | `0.10` | Minimum battery fraction required to engage the starter |
| `stallRpmThreshold` | `350 RPM` | RPM below which a `Running` engine accumulates stall time |
| `stallHoldSec` | `0.45 s` | Sustained low-RPM duration required to transition to `Stalled` |

## Remove

**In edit mode (not playing)**: in Explorer, delete the `OpenChassisIgnition` folder from where you
inserted it (`StarterPlayer > StarterPlayerScripts`, or `StarterGui`). On the next Play the plugin
is gone and vehicles drive with full torque immediately.

**While playing (live removal)**: the folder in `StarterPlayerScripts` / `StarterGui` is only the
template; the running copy is a clone owned by the local player. Switch Explorer to the **Client**
view and delete the running clone:

- installed under `StarterPlayerScripts`: `Players > <your name> > PlayerScripts > OpenChassisIgnition`
- installed under `StarterGui`: `Players > <your name> > PlayerGui > OpenChassisIgnition`

On the next physics tick the hook stops gating torque, unregisters the plugin, and cleans up its
input connections. The vehicle continues driving unchanged.

## Notes

- The plugin registers on place start before seating; installing it mid-session takes effect on the
  next seat entry.
- If installed under `StarterGui`, Roblox clears and re-clones `PlayerGui` on respawn; the new copy
  automatically replaces the stale registration left by the destroyed copy.
- Registering a second live copy with the same plugin id logs a warning and is ignored.
- If `ReplicatedStorage.OpenChassis.Core` is missing, lacks `SDK.registerPlugin`, or is older than
  `0.8.0`, a warning is logged and the plugin stays inactive.

## Verification

- Pure state-machine tests in Lune: `packages/physics/tests/IgnitionPluginTests.luau` (all state
  transitions, aborted crank & cooldown, stall & restart, torque gating, 20 / 60 / 120 / 240 Hz
  frame-rate invariance, and `NaN` / `Inf` / zero / negative `dt` safety).
- Package build: `umbilical build packages/plugins/ignition/default.project.json -o OpenChassis-Ignition.rbxm`.
