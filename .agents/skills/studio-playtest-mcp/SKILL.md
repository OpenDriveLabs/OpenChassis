---
name: studio-playtest-mcp
description: Standard operating procedure for using the official Roblox Studio MCP server to inspect vehicle rigs, run automated playtests, simulate inputs, read console logs, collect telemetry, and capture visual evidence without bypassing Git/Rojo as source of truth.
---

# Studio Playtest & Telemetry via Official Roblox Studio MCP

## Core Rule
- **Git + Rojo is the single source of truth for code.** Never rely on Studio MCP script edits as permanent source code; edit files in `packages/` via Git/Rojo and sync into Studio.
- Use Roblox Studio MCP exclusively for **Studio Ops**: rig inspection, playtest execution, input simulation, console verification, telemetry probes, and visual captures.

## Standard Playtest Procedure

1. **Check Studio Connection & State**:
   - Call `list_roblox_studios` and `get_studio_state`.
   - Ensure Rojo sync is active or the place reflects the current branch.
2. **Inspect Vehicle Rig & Physics Settings**:
   - Use `search_game_tree` and `inspect_instance` to verify:
     - Vehicle `Model` has `CollectionService` tag `Vehicle` and `TuneId` attribute.
     - Zero scripts exist inside the vehicle `Model`.
     - `Workspace.PhysicsSteppingMethod` is checked (expected `Fixed` for optimal 240 Hz baseline).
3. **Start Playtest & Drive**:
   - Call `start_stop_play` to enter Play mode.
   - Use `user_keyboard_input` (e.g., `W`, `A`, `S`, `D`, shift keys) to test throttle, braking, steering, and shifts.
4. **Read Console & Probe Telemetry**:
   - Call `get_console_output` and assert zero errors/warnings from `OpenChassis`.
   - Use `execute_luau` (read-only telemetry probe) to sample speed (`km/h`), RPM, wheel `ω`, slip ratios, suspension compression, and snapshot buffer metrics.
5. **Capture Evidence & Stop**:
   - Call `screen_capture` (or `video_capture` for suspension/multiplayer motion checks).
   - Call `start_stop_play` to exit Play mode cleanly.
