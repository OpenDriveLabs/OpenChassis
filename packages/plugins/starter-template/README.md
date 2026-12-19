# OpenChassis Plugin Starter Template

A minimal, drop-in reference project for third-party OpenChassis plugins. It implements a toggleable **Speed Limiter** (`L` key, `80 km/h`) using only `PluginContext`—zero edits to OpenChassis Core and zero scripts inside vehicle models—and packages cleanly into a standalone `.rbxm`.

## Layout

```text
starter-template/
├── default.project.json       # Umbilical build manifest (declares MinCoreVersion attribute)
├── README.md                  # This guide
└── src/
    ├── StarterPlugin.luau     # Plugin module + pure-Luau computeSpeedLimiterScale helper
    └── Install.client.luau    # Client bootstrap that discovers Core and calls install()
```

---

## 60-Second Fork & Build Guide

### 1. Copy the folder

```powershell
Copy-Item -Recurse packages/plugins/starter-template packages/plugins/my-plugin
```

(Or copy `starter-template/` into your own standalone repository alongside a `rokit.toml`.)

### 2. Rename your plugin

Update these three files:

| File | What to change |
|---|---|
| `default.project.json` | Change `"name"` (e.g. `"MyGameOverboost"`) and `"MinCoreVersion"` if needed |
| `src/StarterPlugin.luau` | Rename file/table, set a unique `PLUGIN_ID` (`"yourname.feature"`), `ACTION_TOGGLE`, and your logic |
| `src/Install.client.luau` | Update `require("./StarterPlugin")`, `TAG`, and `StarterPlugin.install(sdk)` |

### 3. Build an installable `.rbxm` with Umbilical

```powershell
umbilical build packages/plugins/starter-template/default.project.json -o OpenChassis-StarterPlugin.rbxm
```

To test in Roblox Studio:

1. Open a place containing OpenChassis at `ReplicatedStorage.OpenChassis` (`Core` `>= 0.9.0`).
2. Right-click **StarterPlayer > StarterPlayerScripts** (or **StarterGui**) → **Insert from File...** → select `OpenChassis-StarterPlugin.rbxm`.
3. Press **Play**, enter a vehicle, and press **`L`** to toggle the `80 km/h` speed limiter.

Deleting the inserted folder (even live in Client Explorer while playing) cleanly removes hooks, disconnects inputs, and unregisters the plugin.

### 4. Test headlessly in Lune & run quality checks

Keep pure math and state transitions in Luau functions without Roblox API calls (like `computeSpeedLimiterScale`) so you can unit-test them in milliseconds without opening Studio:

```powershell
# Run the Lune test suite (see packages/physics/tests/StarterPluginTests.luau)
lune run packages/physics/tests/run.luau

# Format, lint, and type-check your plugin
stylua --check packages/plugins/starter-template
selene packages/plugins/starter-template
.\scripts\check.ps1 -Fast
```

### 5. Publish

1. Build a clean release `.rbxm`:
   ```powershell
   umbilical build packages/plugins/my-plugin/default.project.json -o MyPlugin.rbxm
   Get-FileHash -Algorithm SHA256 MyPlugin.rbxm
   ```
2. Attach `MyPlugin.rbxm` and its SHA-256 checksum to a GitHub Release (or publish to the Roblox Creator Store).
3. Verify the pre-release checklist:
   - Globally unique `id` (`"namespace.feature"`) and accurate `minCoreVersion`.
   - Zero yields (`task.wait`, `WaitForChild`) and zero table allocations inside `onPhysicsStep`.
   - All `PhysicsModifiers` composed relative to existing values (`*=`, `+=`) so other plugins cooperate.
   - All connections, UI, and custom resources registered on `ctx.cleanup:add(...)` for LIFO teardown.

---

## Further Reading

- [Plugin SDK Developer Guide](../../../docs/guides/plugin-sdk.md) — full `PluginContext` API reference (`input`, `audio`, `network`, `hooks`, `telemetry`, `cleanup`) and `PhysicsModifiers` safety clamps.
- Official standalone reference plugins: [Ignition](../ignition) and [Telemetry Dashboard](../telemetry-dashboard).
- Starter unit tests: [StarterPluginTests.luau](../../physics/tests/StarterPluginTests.luau).
