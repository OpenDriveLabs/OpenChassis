# Learning-0002: A plugin cannot observe its own removal from inside its scripts

- **Date:** 2026-12-09
- **Version:** `v0.8.0`
- **Subsystem:** `packages/plugins`

## Symptom
Deleting the `OpenChassisTelemetryDashboard` folder in Studio during a drive session left the
`ScreenGui` on screen and the plugin registered (two-place Studio run: `guiGoneAfterRemoval = false`).

## Root Cause
`Install.client` listened to `script.AncestryChanged` to uninstall. `Instance:Destroy()` on the
folder destroys the script, which also disconnects connections owned by that script, so the handler
never ran.

## Fix & Guardrail
Removal is detected from the plugin's `onPhysicsStep` hook, which runs in core's context and
survives the deletion: it checks `script:IsDescendantOf(game)` on the `Dashboard` module and defers
`Dashboard.uninstall`. `mount` performs the same check. The guardrail is the two-place Studio run
recorded in the PR (install under `StarterPlayerScripts` and `StarterGui`, drive, delete the folder,
assert the UI is gone and the vehicle keeps accelerating).
