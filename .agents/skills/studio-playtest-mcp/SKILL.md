---
name: studio-playtest-mcp
description: Mandatory end-to-end Roblox Studio drive-test workflow using Umbilical (auto-reconnect sync, logs, eval, hidden/open tests) and Studio MCP. Nothing is done until the vehicle is actually synced, driven in Play mode, and verified with zero Output errors.
---

# Studio Drive Test & Telemetry (Umbilical + Studio MCP)

## Absolute Done Gate
**NEVER declare any vehicle, physics, or runtime task "done" or "working" until it has been synced to Roblox Studio via Umbilical and actually driven in Play mode.**
- If Studio is unavailable or a test fails, explicitly report the blocker and exact failure rather than claiming the feature works.
- **Git + Umbilical** is the single source of truth. Never treat Studio-only edits as canonical; edit files in the repo and let Umbilical sync them automatically.

## Standard Workflow

1. **Verify Umbilical & Auto-Reconnect Sync**:
   - Run `umbilical doctor` to confirm Studio, the Umbilical plugin, and `apps/demo-place/default.project.json` are healthy.
   - Ensure `umbilical serve apps/demo-place/default.project.json` is running (the Studio plugin auto-reconnects with zero permission prompts).
   - Block until the latest edit lands in Studio:
     ```powershell
     umbilical status apps/demo-place/default.project.json --wait
     ```
2. **Inspect Vehicle Rig & Physics Settings**:
   - Use `umbilical eval` or Studio MCP (`search_game_tree`, `inspect_instance`) to verify:
     - Vehicle `Model` has `CollectionService` tag `Vehicle` and `TuneId` attribute.
     - Zero scripts exist inside the vehicle `Model` (once decoupled in Phase 1+).
     - `Workspace.PhysicsSteppingMethod` is checked (`Fixed`).
3. **Enter Play Mode & Actually Drive the Car**:
   - Use Studio MCP `start_stop_play` (or `umbilical test --open` / `umbilical test --hidden` for automated Play Solo assertions).
   - Actively drive the vehicle with `user_keyboard_input`:
     - Accelerate forward (`W`), steer left (`A`) and right (`D`), brake/reverse (`S`), and test any feature-specific controls (e.g., handbrake, shifting, suspension drop).
4. **Verify Zero Errors & Real Telemetry**:
   - Check Output via `umbilical logs --level error,warning` and `get_console_output`: assert **zero errors/warnings** from `OpenChassis`.
   - Probe live telemetry (`execute_luau` / test script): speed (`km/h`), RPM, suspension compression/forces, wheel `ω`, slip ratios, or replication buffer metrics.
5. **Capture Visual Evidence & Stop**:
   - Capture `screen_capture` (or `video_capture` for suspension/driving/multiplayer motion).
   - Exit Play mode cleanly with `start_stop_play`.
