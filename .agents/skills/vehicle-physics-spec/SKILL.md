---
name: vehicle-physics-spec
description: Reference specification for OpenChassis SI units, coordinate conventions, Shapecast energy-capped suspension, Simplified Pacejka tire equations, Fixed-Timestep accumulator invariants, and PluginContext contracts.
---

# OpenChassis Vehicle Physics & SDK Specification

## 1. Units & Coordinates
- **All internal physics (`packages/physics`) MUST use SI units**: `m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`, `s`.
- Convert to/from Roblox `studs` strictly via `Units` (`STUDS_PER_METER = 1 / 0.28`).
- Local vehicle axes: Forward = `-Z`, Right = `+X`, Up = `+Y`.

## 2. Suspension Invariants (ADR-0002)
- Contact detection: `Shapecast` (`Spherecast` / `Blockcast`) -> hit distance, surface normal, `Enum.Material`, and `Wetness` attribute.
- Force application: `ApplyImpulseAtPosition` with analytically **energy-capped damping** so 20 FPS never overshoots or injects energy.
- Axle-oriented architecture (`Axles`) supporting Bump/Rebound asymmetry, progressive springs + bump stops, per-axle Anti-Roll Bars, dynamic Camber gain, Ackermann steering, and Anti-Dive / Anti-Squat.
- Primary tuning via **Natural Frequency (`Hz`)** and **Damping Ratios**, auto-calibrated by corner mass, with optional manual SI overrides.

## 3. Tire Invariants (ADR-0003)
- **Simplified Pacejka (`B, C, D, E`)** + **Combined Slip (Kamm friction ellipse)** + **Tire Load Sensitivity** + **Camber modulation**.
- **Low-Speed Transition (0–10 km/h)**: smooth transition to static/viscous grip so vehicles hold still on slopes without division-by-zero jitter.
- **Per-Wheel Rotational Inertia (`ω`)**: integrated inside the fixed-timestep loop for authentic wheelspin, lockups, ABS, and TCS.

## 4. FPS-Independence & Multiplayer (ADR-0002, ADR-0004)
- **Fixed-Timestep Accumulator (`1/60s` or `1/120s`)**: identical 0–100 km/h and drop behavior verified at **20, 60, and 240 FPS** in Lune.
- **Multiplayer**: 20 Hz `UnreliableRemoteEvent` + binary `buffer` snapshots (`workspace:GetServerTimeNow()`), 100 ms playback buffer interpolated in `PreRender` via `workspace:BulkMoveTo`.

## 5. Plugin SDK Contract (`PluginContext`)
- Plugins must declare `minCoreVersion` (checked via `Version.satisfiesMinVersion`).
- Plugins must use `ctx.input` (IAS), `ctx.audio` (Audio API), `ctx.network`, `ctx.telemetry` (read-only), `ctx.hooks` (validated modifiers), and `ctx.cleanup`.
