> 📁 Research base — [index](../README.md) · Roblox engine
> Related raw unverified archive material omitted from repository.

# 3. Networking: Server Authority vs. Network Ownership

## 3.1 Two viable architectures
| | **A. Server authority (2026)** | **B. Classic: driver network ownership** |
|---|---|---|
| Configuration | `Workspace.AuthorityMode = Server`, NextGenerationReplication, `UseFixedSimulation`, `PlayerScriptsUseInputActionSystem`, `SignalBehavior = Deferred`, StreamingEnabled | `VehicleSeat` / `BasePart:SetNetworkOwner(player)` |
| Who simulates | **Server** (authoritative) + **client predicts** and rolls back | The driver's **client** simulates the car |
| Perceived latency | Hidden by prediction | Zero for the driver |
| Exploits (teleport, speed hacks) | **Hard**: the server decides | **Easy**: the client dictates position |
| Player-to-player collisions | Consistent (single world) | Each client sees the other "delayed"; inconsistent crashes |
| Server cost | High (all vehicles simulated) | Low |
| Maturity | Recent (2026): verify doc limitations before production | Mature |

**Recommendation [INFERENCE]:** write the core as **pure** and **deterministic** (identical code in both architectures), start with **A** if the game is competitive, and fall back to **B** if server cost or current doc limitations block it.

## 3.2 Official server authority pattern (summarized from docs)
- Core logic lives in callbacks bound via `BindToSimulation`, inside **a single `ModuleScript` initialized on both client and server**.
- Official example: `ModuleScript` **`Simulation`** in `ReplicatedStorage`, with a `Script` **`ServerLoader`** and a `LocalScript` **`ClientLoader`** as children, both calling `require(script.Parent)` and `Simulation:Initialize()`.
  > ⚠️ Scripts inside `ReplicatedStorage` do not execute with `RunContext = Legacy`. If the loaders fail to run, use `Script` instances with `RunContext = Server` and `RunContext = Client`, or place loaders in `ServerScriptService` and `StarterPlayerScripts` **[INFERENCE, verify in Studio]**.
- Input: read `InputAction` for **all** players inside simulation; client and server receive the exact same input for the same frame.
- State: properties with simulation access are predicted automatically; custom state lives in **attributes** on predicted instances. Any attribute mismatch triggers a **full rollback**.
- Visuals (audio, particles, spinning wheels, dust): bind to `RenderStepped`, **reading** simulation outputs. Never run visuals inside simulation.
- Smoothing: the engine decouples invisible simulation from visible rendering and smooths with `TweenService:SmoothDamp`.

## 3.3 Determinism (so rollbacks do not snap the car)
- Do not call `math.random()` without a synchronized seed inside the core; use deterministic noise keyed from `time()` and position.
- Do not keep hidden state in Lua tables that is not mirrored in attributes: on resimulation, Lua tables do **not** rewind. **Every** state variable ($\Omega$, deflections $u$/$v$, rpm, gear, shift timers, ABS state) must live in an attribute **or** be recomputed from synchronized state.
- Keep wheel iteration order fixed (array index, never `pairs` over a dictionary).

## 3.4 Classic model (B)
- Call `SetNetworkOwner(driver)` when the player enters the seat and `SetNetworkOwner(nil)` (server) when they exit and the car stops.
- Server-side validation: plausible max speed, teleport check (distance/time), impossible acceleration. Correct gently rather than only kicking.
- Other players' inputs for FX (engine audio) via `UnreliableRemoteEvent` at 10–20 Hz.
