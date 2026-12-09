# Learning-0003: A `StarterGui` plugin install is replaced on every respawn

- **Date:** 2026-12-09
- **Version:** `v0.8.0`
- **Subsystem:** `packages/plugins`

## Symptom
With the dashboard inserted under `StarterGui`, the HUD worked until the player respawned; after
that, sitting in a vehicle showed no HUD (Studio run: `dashboard ScreenGui missing after respawn`).

## Root Cause
Roblox empties `PlayerGui` on respawn and copies `StarterGui` again, so the package folder (and the
`Dashboard` module state) is a new instance. The previous copy stayed registered under the same
plugin id while the player was out of the seat (its removal check only runs in `mount` or a live
hook), so the new copy's `register` was rejected as a duplicate; the old copy then unregistered
itself on the next seat entry, leaving no plugin.

## Fix & Guardrail
The registered plugin exposes `owner` (its `Dashboard` module) and `dispose`. `Dashboard.install`
replaces a registration whose owner is no longer in the DataModel and still rejects live duplicates,
and `uninstall` only unregisters if the registered plugin is its own copy. Guardrail: the two-place
Studio run (drive, respawn, drive again, remove) recorded in the PR; it fails with the earlier artifact.
