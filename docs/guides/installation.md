# Installation & Setup Guide

OpenChassis distributes clean, modular packages through [GitHub Releases](https://github.com/OpenDriveLabs/OpenChassis/releases) so you never have to strip out internal test harnesses to put vehicles in your game.

Choose the option that fits your workflow:

---

## Option A — Plug-and-Play Kit (`OpenChassis-Kit.rbxm`) *(Recommended)*

Best for adding OpenChassis directly into an existing Roblox experience without extra tooling.

1. Download **`OpenChassis-Kit.rbxm`** from the desired release channel on [GitHub Releases](https://github.com/OpenDriveLabs/OpenChassis/releases) (and optionally verify it against `SHA256SUMS.txt`).
2. Right-click `Workspace` (or `ReplicatedStorage`) in Roblox Studio → **Insert from File…** → select `OpenChassis-Kit.rbxm`.
3. Drag each inner folder to its target Roblox service:

| Folder inside `OpenChassis-Kit` | Move to Roblox Service | Purpose |
|---|---|---|
| `1_PutIn_ReplicatedStorage/OpenChassis` | `ReplicatedStorage` | Shared `Physics` + `Core` runtime modules |
| `2_PutIn_ServerScriptService/OpenChassisServer` | `ServerScriptService` | Single server bootstrap (`OpenChassisCore.Server.start()`) |
| `3_PutIn_StarterPlayerScripts/OpenChassisClient` | `StarterPlayer/StarterPlayerScripts` | Single client bootstrap (`OpenChassisCore.Client.start()`) |
| `4_Optional_Workspace_ExampleCar/DemoCar` | `Workspace/Vehicles` *(optional)* | Pre-rigged example car to test immediately |

4. Delete `INSTALL_README` and the empty numbered wrapper folders.

### Required Workspace & Place Checklist

| Setting / Requirement | Value | Why |
|---|---|---|
| `Workspace.PhysicsSteppingMethod` | **`Fixed`** | Deterministic fixed-step physics matching OpenChassis expectations |
| `Workspace.Gravity` | `196.2` (default) or match Tune `GravComp` | Keeps physical mass/spring equilibrium accurate |
| Vehicle `Model` tag | `CollectionService` tag **`Vehicle`** | Lets the centralized runtime discover every car automatically |
| Vehicle `Model` attribute | `TuneId` (string, e.g. `"Default"`) | Maps the car to a Tune preset in `Core/Shared/Tunes` |
| Scripts inside vehicle `Model` | **None (0)** | Prevents duplicated script lag and desync |
| `StreamingEnabled` | Compatible (test with distant spawns if enabled) | Server keeps registry authoritative |
| Collision groups | Optional (do not block wheel sweeps against track geometry) | Shapecast suspension needs track surfaces collidable |

### Optional Standalone Plugins
1. Download **`OpenChassis-TelemetryDashboard.rbxm`** (live speed/RPM/gear HUD) and/or **`OpenChassis-Ignition.rbxm`** (`Off` / `Accessory` / `Cranking` / `Running` / `Stalled` ignition state machine with starter cranking and torque gating).
2. Drop the `.rbxm` directly into `StarterPlayer/StarterPlayerScripts` — each plugin validates `minCoreVersion`, survives respawns, and cleans up automatically when removed.
3. See [Telemetry Dashboard Guide](../plugins/telemetry-dashboard.md) and [Ignition Plugin Guide](../plugins/ignition.md) for details.

---

## Option B — Pure Library (`OpenChassis.rbxm`) *(Advanced)*

For developers who already manage their own server/client bootstraps or use custom frameworks (Knit, custom loaders, etc.):

1. Download **`OpenChassis.rbxm`** and place it inside `ReplicatedStorage` (rename the root folder to `OpenChassis`).
2. Call `require(ReplicatedStorage.OpenChassis.Core).Server.start()` once from the server and `require(ReplicatedStorage.OpenChassis.Core).Client.start()` once from the client.

---

## Option C — Clean Demo Place (`OpenChassis-Demo.rbxl`) *(Instant Drive)*

Best for trying OpenChassis in 10 seconds with zero setup:

1. Download **`OpenChassis-Demo.rbxl`** from GitHub Releases.
2. Open it in Roblox Studio and press **Play** — `PhysicsSteppingMethod = Fixed`, the test track, and `DemoCar` are already configured (zero internal test harnesses bundled).

---

## Option D — Contributor Source Sync (Cloud Place + Umbilical + MCP)

For developing OpenChassis itself with live sync to the official Cloud Place (**`OpenChassis Test`**) and **Antigravity Desktop** MCP tools:

```powershell
# 1. Install pinned tools (zero Python required)
rokit install

# 2. Install the Umbilical 0.7.1 Studio plugin and verify health
umbilical plugin install
umbilical doctor

# 3. Verify static gate + Bug Hunter locally
.\scripts\check.ps1
.\scripts\bug-hunt.ps1

# 4. Live-sync into the open Cloud Place ("OpenChassis Test")
umbilical serve apps/demo-place/default.project.json
```

> **Why Cloud Place?** A published Cloud Place supports full **Roblox Studio MCP** inspection/playtesting plus asset uploads (audio, meshes, models) via Studio Asset Manager / Open Cloud, while keeping pure source code version-controlled cleanly in Git.

## Verifying Downloads

```powershell
# Windows PowerShell
Get-FileHash OpenChassis-Kit.rbxm -Algorithm SHA256
# Compare with SHA256SUMS.txt
```
