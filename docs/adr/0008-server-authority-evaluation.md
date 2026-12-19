# ADR-0008: Roblox Server Authority Evaluation & v2.x Migration Path

- **Status:** Accepted
- **Date:** 2026-12-19
- **Deciders:** OpenDriveLabs Maintainers
- **Related:** [ADR-0002](./0002-shapecast-suspension-and-fps-invariance.md), [ADR-0004](./0004-snapshot-replication-and-plugin-sdk.md), [ADR-0005](./0005-clean-layered-dod-architecture.md), [ADR-0006](./0006-backward-euler-wheel-tire-coupling.md), [ADR-0007](./0007-nextgen-gta6-physics-architecture.md)
- **Tracks:** [#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54)

## Context

OpenChassis `v1.0.0` simulates the active vehicle on the driver's client under Roblox's classic network ownership model (`VehicleSeat:SetNetworkOwner(player)` in `ChassisInitializer.luau`, stepping on `RunService.PreSimulation` in `DriveSession.luau`), while streaming compact 44-byte binary snapshots over `UnreliableRemoteEvent` at `20 Hz` (`7.04 Kbps` per vehicle) through `NetworkRelay.luau` into each remote observer's `100 ms` `SnapshotBuffer` and batched `Workspace:BulkMoveTo` pass (`RemoteReplicator.luau`, [ADR-0004](./0004-snapshot-replication-and-plugin-sdk.md), [smooth-multiplayer spec](../specs/smooth-multiplayer.md)).

Roblox's **Server Authority** architecture introduces an engine-native alternative built on `Workspace.AuthorityMode = Enum.AuthorityMode.Server`, `Workspace.UseFixedSimulation`, NextGenerationReplication, `PlayerScriptsUseInputActionSystem`, `SignalBehavior = Deferred`, StreamingEnabled, and `RunService:BindToSimulation(fn, Enum.StepFrequency.Hz60, priority)` ([09-roblox-engine/01-solver-timestep-and-fixed-simulation.md](../research/09-roblox-engine/01-solver-timestep-and-fixed-simulation.md), [03-networking-authority-and-replication.md](../research/09-roblox-engine/03-networking-authority-and-replication.md)).

Issue [#54](https://github.com/OpenDriveLabs/OpenChassis/issues/54) asks whether OpenChassis should replace [ADR-0004](./0004-snapshot-replication-and-plugin-sdk.md) with Server Authority for `v1.0.0`, or retain Client Network Ownership + Binary Snapshot Replication as the stable `v1.0.0` default while defining a deterministic opt-in migration path for `v2.x`.

## Technical Evaluation

### 1. What Server Authority Fixes

1. **Engine-Managed Fixed Simulation Cadence:** `RunService:BindToSimulation` invokes the vehicle callback at a fixed `60 Hz` step (`Enum.StepFrequency.Hz60` is the engine maximum) independent of render FPS, removing client frame-rate scheduling jitter from `PreSimulation` ([01-solver-timestep-and-fixed-simulation.md](../research/09-roblox-engine/01-solver-timestep-and-fixed-simulation.md) §1.1). Internal wheel substeps (`>= 4` substeps at `<= 1/240 s`) and implicit-Euler tire relaxation ([ADR-0006](./0006-backward-euler-wheel-tire-coupling.md), [ADR-0007](./0007-nextgen-gta6-physics-architecture.md)) remain mandatory inside the `60 Hz` step because wheel spin (`~19 Hz`) and tire relaxation still sit past the `16.7 ms` explicit stability boundary.
2. **Authoritative Anti-Cheat:** Because the server computes the authoritative forces and pose, client-side speed hacks, teleportation, and forged torque multipliers are eliminated at the simulation root rather than mitigated via heuristic server bounds checks ([03-networking-authority-and-replication.md](../research/09-roblox-engine/03-networking-authority-and-replication.md) §3.1).
3. **Consistent Vehicle-to-Vehicle Collisions:** A single authoritative physics world removes the mutual-delay collision discrepancy of client-owned vehicles, eliminating the `CollisionMode = "KinematicSolid" | "None"` ramming trade-off documented in [ADR-0004](./0004-snapshot-replication-and-plugin-sdk.md).

### 2. What Server Authority Replaces vs. Preserves (`ADR-0004`)

| Component | Under `ADR-0004` (`v1.0.0`) | Under Server Authority (`v2.x` Opt-In) |
|---|---|---|
| **Ownership & Handoff** | `driveSeat:SetNetworkOwner(player)` / `nil` on seat entry/exit | Server always authoritative; driver client predicts via `InputAction` |
| **Remote Replication** | `SnapshotPublisher` -> `NetworkRelay` -> `SnapshotCodec` (44 B, `20 Hz`) -> `SnapshotBuffer` -> `RemoteReplicator` (`BulkMoveTo`) | **Replaced** by engine NextGenerationReplication, client prediction/rollback, and `TweenService:SmoothDamp` visual decoupling |
| **Pure Physics Core** | `packages/physics` pure-SI DOD modules | **Preserved 100% unchanged** (`--!strict --!native --!optimize 2`, zero Roblox APIs) |
| **Input System** | Roblox Input Action System (`InputActionRig`) | **Preserved** (`InputAction:GetState()` is Simulation Access ✓ and Safe on client + server) |
| **Visuals & Audio** | `PreRender` visual wheels, `AudioRig`, `TireDeformRig`, `TireVfxRig` | **Preserved** (strictly read-only in `PreRender`/`RenderStepped`, reading predicted attributes) |

### 3. Hard Engine Constraints & Risks

#### Rollback & Resimulation Determinism
Under Server Authority, any prediction divergence between client and server causes the client to rewind predicted instances and re-execute `BindToSimulation` callbacks from an earlier tick ([01-solver-timestep-and-fixed-simulation.md](../research/09-roblox-engine/01-solver-timestep-and-fixed-simulation.md) §1.1, [03-networking-authority-and-replication.md](../research/09-roblox-engine/03-networking-authority-and-replication.md) §3.3):

- **Lua tables do not rewind:** Module-level and session-scoped tables (`DriveState`, `PowertrainState`, `SuspensionState`, `IgnitionState`) retain post-divergence values across rollback and cause severe snapping/rubber-banding ([05-known-issues-and-fixes.md](../research/09-roblox-engine/05-known-issues-and-fixes.md) #11). Every persistent state variable (`rpm`, `gear`, `shiftTimer`, `boostBar`, per-wheel `omega`, carcass deflections `u`/`v`, thermal nodes, ABS/TCS timers) must be stored in **predicted Instance attributes** or purely recomputed from synchronized state.
- **Clock and iteration determinism:** Simulation callbacks must use synchronized `time()` (rewound on rollback), never `os.clock()`, `tick()`, or `os.time()`. Unseeded `math.random()` is forbidden, and corner loops must iterate strictly by fixed array index (`1..N`), never dictionary `pairs`.

#### 64-Attribute Replication Limit per Instance
Roblox only replicates the **first 64 attributes** per `Instance`, with attribute names `<= 50` characters and string values `<= 50` characters ([02-simulation-apis-and-thread-safety.md](../research/09-roblox-engine/02-simulation-apis-and-thread-safety.md)). A full `v2.0` vehicle (chassis + powertrain + 4 corners × `12–16` wheel/thermal/relaxation fields + plugin state) exceeds 64 attributes if placed on `#Weight` alone, silently dropping replicated fields and triggering perpetual rollbacks. State **must** be partitioned across predicted instances: chassis/powertrain attributes on `#Weight`, and per-wheel state on each wheel's `Attachment` (`WheelFL`, `WheelFR`, `WheelRL`, `WheelRR` — 64 attributes per corner).

#### Simulation Access & Thread-Safety Constraints
Calling any API lacking **Simulation Access** inside `BindToSimulation` throws a runtime error ([01-solver-timestep-and-fixed-simulation.md](../research/09-roblox-engine/01-solver-timestep-and-fixed-simulation.md) §1.1, [02-simulation-apis-and-thread-safety.md](../research/09-roblox-engine/02-simulation-apis-and-thread-safety.md)):

| Category | Verified Engine Behavior | Impact on OpenChassis |
|---|---|---|
| **Allowed & Thread-Safe** | `WorldRoot:Raycast`, `WorldRoot:Spherecast`, `BasePart:GetVelocityAtPosition`, `InputAction:GetState()` | Safe inside both `BindToSimulation` and `BindToSimulationParallel` (`Actor`). Prefer `Spherecast` over `Shapecast` (`Unsafe`, misses initial overlap). |
| **Allowed (ReadSafe / Unsafe Write)** | `BasePart.CFrame`, `AssemblyLinearVelocity`, `AssemblyAngularVelocity`, `AssemblyCenterOfMass`, `AssemblyMass`, `VectorForce`, `Torque`, `Workspace.GlobalWind`, predicted `GetAttribute`/`SetAttribute` (write **only** inside simulation) | Consolidate to one `VectorForce` (`RelativeTo = World`, `ApplyAtCenterOfMass = true`) + one `Torque` on `#Weight` ([04-applying-forces-and-contact.md](../research/09-roblox-engine/04-applying-forces-and-contact.md) §4.1). Avoid `ApplyImpulse` (`Unsafe`, single-step spike vs. 4-worldstep distribution). |
| **Forbidden in Simulation (Error)** | `BasePart:GetRenderCFrame()`, `BasePart.RootPriority`, `Instance:Destroy()`, reparenting (`Parent = ...`), `AudioPlayer`, `Motor6D`, `Bone` (`TireDeformRig`), `ParticleEmitter`/`Trail` (`TireVfxRig`), `Players.LocalPlayer:GetMouse()` | `DriveSession.luau`'s `os.clock()` auto-flip timers, mouse-steer `GetMouse()` polling, and `PluginHost` `BindableEvent` firing cannot execute inside `BindToSimulation`. Visual/audio/HUD updates must stay read-only in `PreRender`. |

#### Plugin SDK Determinism (`PluginContext` / `PluginHost`)
In `v1.0.0`, `PluginHost.luau` mounts plugins exclusively on the driver's client, uses `BindableEvent` channels (`ctx.network`), and lets hooks mutate closure-scoped Lua tables (`Ignition.luau` holds local `state`, `toggleQueued`, `requireReleaseBeforeCrank` and connects `Pressed`/`Released` events — see [Ignition Plugin Guide](../plugins/ignition.md)). Under Server Authority, any plugin modifying physics (`torqueMultiplier`, `brakeBiasOffset`, `rideHeightOffsetMeters`, `extraForceWorld`) **must** run identically on server and predicting client with zero hidden closure state, reading inputs only via `InputAction:GetState()` and persisting state only in namespaced predicted attributes. Purely visual/HUD plugins (`TelemetryDashboard`) remain client-only in `PreRender`.

#### Latency Feel, Server CPU Scaling, and Place-Wide Lock-In
- **150 ms+ ping driving feel:** On high-latency or mobile connections, prediction misses during aggressive cornering or car-to-car contact induce rollback corrections. Client ownership + `100 ms` remote playback interpolation gives the driver zero-latency control and smooth `120–240 Hz` remote playback with zero rollback rubber-banding.
- **Server CPU budget:** Simulating 30–60 full vehicles shifts CPU cost from distributed driver clients onto a single server instance unless sharded across `Actor`s via `BindToSimulationParallel`.
- **Place-wide prerequisites:** Requiring `Workspace.AuthorityMode = Server`, NextGenerationReplication, `UseFixedSimulation`, `SignalBehavior = Deferred`, and StreamingEnabled in `v1.0.0` would break plug-and-play adoption of `OpenChassis-Kit.rbxm` in existing Roblox experiences that cannot change place-wide replication settings.

### 4. Architecture Comparison Summary

| Criterion | Client Ownership + 20 Hz Binary Snapshots (`ADR-0004`, `v1.0.0`) | Server Authority + `BindToSimulation` (`v2.x` Opt-In) |
|---|---|---|
| **Driver feel @ 150 ms ping** | Zero latency, zero rollback rubber-banding | Hidden by prediction, but mispredictions roll back |
| **Remote observer smoothness** | `100 ms` ring buffer + slerp + `BulkMoveTo` (`<= 0.05 ms` p95) | Engine-managed prediction + `SmoothDamp` |
| **Replication bandwidth** | `7.04 Kbps` / vehicle (`44 B @ 20 Hz`; budget `<= 32 Kbps`) | Engine-managed predicted properties + attributes |
| **Anti-cheat & ramming parity** | Heuristic server relay validation; `CollisionMode` trade-off | Authoritative server kinematics & unified collisions |
| **Server CPU scaling** | Low (distributed to driver clients) | High (all active vehicles simulated on server) |
| **Drop-in place compatibility** | Works in any Roblox place out of the box | Requires place-wide `AuthorityMode` + `UseFixedSimulation` |
| **Existing `PluginContext` plugins** | 100% compatible today | Requires deterministic `onSimulationStep` + attribute state |

## Decision

1. **Retain Client Network Ownership + 20 Hz Binary Snapshot Relay (`ADR-0004`) as the stable `v1.0.0` default.**
   - No runtime changes are made for `v1.0.0`. The existing pipeline is battle-tested across multi-FPS (`20–240 Hz`), delivers `7.04 Kbps/vehicle` (`4.5x` below the `32 Kbps` budget in [docs/benchmarks/README.md](../benchmarks/README.md)), preserves zero-rollback responsiveness on `150 ms` ping, and guarantees plug-and-play compatibility across all Roblox places and `v1.0` plugins.
2. **Adopt an Opt-In `v2.x` Server Authority Migration Path (Phase 2.4, [Master Roadmap](../roadmap.md)).**
   - Because `packages/physics` is already strictly pure-SI, zero-allocation, deterministic, and isolated from Roblox APIs ([ADR-0005](./0005-clean-layered-dod-architecture.md), [ADR-0007](./0007-nextgen-gta6-physics-architecture.md)), adding Server Authority in `v2.x` requires **only a new runtime world adapter** — zero rewrites of physics math:
     1. **Shared Adapter Module:** Introduce `packages/core/src/Shared/ServerAuthorityRuntime.luau`, required and initialized by both `Bootstrap.server.luau` (`RunContext = Server`) and `Bootstrap.client.luau` (`RunContext = Client`). Detect `Workspace.AuthorityMode == Enum.AuthorityMode.Server`; otherwise fall back cleanly to the `ADR-0004` `PreSimulation` + `NetworkRelay` runtime.
     2. **Single-Actuator World Boundary:** Replace per-corner `VectorForce` instances with one net `VectorForce` (`RelativeTo = World`, `ApplyAtCenterOfMass = true`) + one `Torque` (`RelativeTo = World`) on `#Weight`, using thread-safe `WorldRoot:Spherecast` and `BasePart:GetVelocityAtPosition` ([04-applying-forces-and-contact.md](../research/09-roblox-engine/04-applying-forces-and-contact.md)).
     3. **Partitioned Predicted Attribute Schema (`<= 64` per Instance):**
        - `#Weight` (`~18` attributes, names `<= 20` chars): `OC_Rpm`, `OC_Gear`, `OC_Shifting`, `OC_ShiftTimer`, `OC_ShiftTarget`, `OC_ThrSmooth`, `OC_BrkSmooth`, `OC_RevLimit`, `OC_BoostBar`, `OC_Steer`, `OC_Abs`, `OC_Tcs`, `OC_Esc`, plus deterministic plugin prefix `OCP_*` (e.g., `OCP_IgnPhase`, `OCP_IgnPre`, `OCP_IgnCrank`, `OCP_IgnCool`, `OCP_IgnStall`, `OCP_IgnBat`, `OCP_IgnFault` — 7 attributes total for `IgnitionLogic`).
        - Each wheel `Attachment` (`WheelFL`..`WheelRR`, `~12` attributes each): `W_Omega`, `W_DeflU`, `W_DeflV`, `W_Travel`, `W_Steer`, `W_Grounded`, `W_TTread`, `W_TBulk`, `W_TGas`, `W_Wear`, `W_Flat`, `W_RotorT`.
     4. **Deterministic Plugin SDK v2 Split:** Extend `PluginContext.hooks` with `onSimulationStep(telemetry, inputState, attrs, dt, outModifiers)` (pure, server+client, state stored exclusively in namespaced predicted attributes) while keeping `onRenderStep` client-only for audio, HUD, and VFX. Pure modules like `IgnitionLogic.luau` already satisfy this contract with zero math changes.

### Minimal Reference Prototype (`v2.x`, Not Wired in `v1.0.0`)

The following minimal `ReplicatedStorage` shared module illustrates the exact `BindToSimulation` adapter pattern unlocked by `packages/physics` (zero runtime changes in `v1.0.0`):

```luau
--!strict
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Physics = require(script.Parent.Parent.Physics) -- pure-SI core (unchanged)
local Powertrain, Units = Physics.Powertrain, Physics.Units

-- Called identically by Bootstrap.server.luau and Bootstrap.client.luau when
-- Workspace.AuthorityMode == Enum.AuthorityMode.Server and UseFixedSimulation is enabled.
local function bindVehicleSimulation(
	weight: BasePart,
	wheelAttachments: { Attachment }, -- fixed array order 1..4 (never dictionary pairs)
	netForce: VectorForce, -- ApplyAtCenterOfMass = true, RelativeTo = World
	netTorque: Torque, -- RelativeTo = World
	throttleAction: InputAction,
	brakeAction: InputAction,
	tune: Physics.BasicPowertrainTune
)
	local ptState = Powertrain.createState(tune) -- scratch struct hydrated from attributes every tick
	local ptOut = Powertrain.step(ptState, tune, {
		rawThrottle = 0, rawBrake = 0, forwardSpeedMs = 0, driveWheelAvgRadSec = 0,
		autoMode = true, pBrake = false, clutchHeld = false,
		shiftUpQueued = false, shiftDownQueued = false, isOn = true,
	}, 0)

	RunService:BindToSimulation(function(dt: number)
		-- 1. Hydrate state exclusively from predicted attributes (rewinds automatically on rollback).
		ptState.rpm = (weight:GetAttribute("OC_Rpm") :: number?) or tune.idleRpm
		ptState.gear = (weight:GetAttribute("OC_Gear") :: number?) or 1
		ptState.shiftTimer = (weight:GetAttribute("OC_ShiftTimer") :: number?) or 0
		ptState.shifting = weight:GetAttribute("OC_Shifting") == true

		-- 2. Read synchronized inputs + Simulation-Access physics state (no os.clock / GetMouse).
		local rawT = if throttleAction:GetState() == true then 1 else 0
		local rawB = if brakeAction:GetState() == true then 1 else 0
		local vSi = weight.AssemblyLinearVelocity * Units.METERS_PER_STUD
		local forwardMs = vSi:Dot(weight.CFrame.LookVector)

		local omegaSum = 0
		for i = 1, #wheelAttachments do
			omegaSum += math.abs((wheelAttachments[i]:GetAttribute("W_Omega") :: number?) or 0)
		end

		-- 3. Step pure-SI core (internal >= 4 wheel substeps for <= 1/240 s stability).
		Powertrain.step(ptState, tune, {
			rawThrottle = rawT, rawBrake = rawB, forwardSpeedMs = forwardMs,
			driveWheelAvgRadSec = omegaSum / math.max(#wheelAttachments, 1),
			autoMode = true, pBrake = false, clutchHeld = false,
			shiftUpQueued = false, shiftDownQueued = false, isOn = true,
		}, dt, ptOut)

		-- 4. Apply single net SI->Roblox force & torque; write updated predicted attributes.
		netForce.Force = weight.CFrame.LookVector * (ptOut.aeroDragN * Units.FORCE_N_TO_ROBLOX)
		netTorque.Torque = Vector3.zero
		weight:SetAttribute("OC_Rpm", ptState.rpm)
		weight:SetAttribute("OC_Gear", ptState.gear)
		weight:SetAttribute("OC_ShiftTimer", ptState.shiftTimer)
		weight:SetAttribute("OC_Shifting", ptState.shifting)
	end, Enum.StepFrequency.Hz60, 2000)

	-- Visuals (wheel Motor6D, TireDeformRig, TireVfxRig, AudioRig) remain strictly read-only
	-- in RunService.PreRender, reading OC_* / W_* attributes and GetRenderCFrame().
end
```

## Consequences

### Positive
- **`v1.0.0` ships stable and predictable:** Zero risk of rollback rubber-banding on `150 ms` ping, zero server-CPU regression, and drop-in installation in any Roblox place without altering place-wide `Workspace` properties.
- **Zero wasted physics work:** Every `v1.0` and `v2.0` module in `packages/physics` already obeys deterministic pure-SI DOD contracts and drops straight into `BindToSimulation` when `v2.x` Server Authority opt-in lands.
- **Clear engineering blueprint:** Attribute partitioning (`#Weight` vs. wheel `Attachment`s), Simulation Access allowlists, and deterministic `PluginContext` hook boundaries are documented before any `v2.x` runtime code is written.

### Negative / Trade-offs
- **`v1.0.0` retains client-owned anti-cheat limits:** Competitive experiences on `v1.0.0` still rely on `NetworkRelay` authorization/rate-limiting and server-side plausibility checks rather than full server-authoritative kinematics until `v2.x` opt-in ships.
- **Dual-adapter maintenance in `v2.x`:** Supporting both classic `ADR-0004` replication and opt-in Server Authority in `v2.x` requires maintaining two thin world adapters over the shared `packages/physics` core.

### Compliance & Verification
- **`v1.0.0` replication & soak gates (Lune CI):** `packages/physics/tests/MultiplayerTests.luau` (44-byte codec fuzz, `100 ms` interpolation, shortest-path slerp, `150 ms` extrapolation cap) and `packages/physics/tests/MultiplayerSoakTests.luau` (two-client driver handoff engine-state/ignition parity for [#56](https://github.com/OpenDriveLabs/OpenChassis/issues/56) and 30-minute four-client accelerated soak with 24 handoffs, 5% loss, 2% out-of-order delivery, and `30–180 ms` jitter for [#60](https://github.com/OpenDriveLabs/OpenChassis/issues/60)).
- **Static & docs gates (`.\scripts\check.ps1`):** `stylua --check`, `selene`, `luau-lsp analyze`, and `scripts/check-docs-sync.luau`.
- **Future `v2.x` Server Authority entry gate:** Studio rollback determinism suite verifying zero attribute-mismatch snaps across `0–200 ms` simulated lag, `<= 64` attributes per predicted `Instance`, and zero Simulation Access errors inside `BindToSimulation`.
