> 📁 Research base — [index](../README.md) · Luau Architecture

# 3. Module Contracts (Types and Units)

> ⚠️ Code **not executed in Roblox Studio**. The wheel/tire logic was validated in a **JavaScript copy** of the same algorithm (see `05-tests-and-validation.md`). The types use `read`, which requires the New Type Solver.

## `Core/Types` (ModuleScript)
```lua
--!strict
-- Core/Types: system contracts. All quantities are in SI (m, kg, s, N, rad).

export type TireParams = {
	read radius: number,              -- R0, unloaded radius (m)
	read rimRadius: number,           -- rim radius (m)
	read verticalStiffness: number,   -- Cz (N/m)
	read slipStiffnessX: number,      -- Cx, longitudinal slip stiffness (N per unit slip)
	read corneringStiffness: number,  -- Cy, cornering stiffness (N/rad)
	read muPeak: number,              -- peak μ at nominal load
	read muSlideRatio: number,        -- sliding μ / peak μ (0..1)
	read loadSensitivity: number,     -- dμ/μ per unit df_z (e.g. -0.17)
	read nominalLoad: number,         -- Fz0 (N)
	read relaxX: number,              -- σκ, longitudinal relaxation length (m)
	read relaxY: number,              -- σα, lateral relaxation length (m)
	read rollingResistance: number,   -- Crr (dimensionless)
	read wheelInertia: number,        -- I_w (kg·m²)
	read lowSpeedDamping: number,     -- c_low (N·s/m)
	read lowSpeedFadeStart: number,   -- v1 (m/s)
	read lowSpeedFadeEnd: number,     -- v2 (m/s)
}

export type SuspensionParams = {
	read restLength: number,          -- free length from mount point to wheel center (m)
	read travel: number,              -- usable travel (m)
	read stiffness: number,           -- k at the wheel (N/m)
	read preload: number,             -- (N)
	read bumpDamping: number,         -- c compression (N·s/m)
	read reboundDamping: number,      -- c rebound/extension (N·s/m)
	read damperKnee: number,          -- knee velocity (m/s)
	read highSpeedRatio: number,      -- slope factor above the knee (0..1)
	read bumpStopRange: number,       -- (m) before full bump
	read bumpStopStiffness: number,   -- (N/m²) quadratic bump stop
}

export type WheelConfig = {
	read name: string,                -- Attachment name ("Wheel_FL")
	read mountLocal: Vector3,         -- mount point in chassis frame (m)
	read side: number,                -- +1 left, -1 right
	read axle: number,                -- 1 front, 2 rear
	read steerable: boolean,
	read driven: boolean,
	read handbrake: boolean,
	read tire: TireParams,
	read suspension: SuspensionParams,
}

export type AeroParams = {
	read dragArea: number,            -- Cd·A (m²)
	read sideArea: number,            -- Cs·A_side (m²)
	read liftAreaFront: number,       -- CL_f·A (m²), >0 lift, <0 downforce
	read liftAreaRear: number,
}

export type VehicleConfig = {
	read massKg: number,
	read wheelbase: number,           -- L (m)
	read track: number,               -- t (m)
	read ackermann: number,           -- 0..1
	read maxSteer: number,            -- rad
	read antiRollFront: number,       -- N/m (compression difference)
	read antiRollRear: number,
	read brakeTorqueFront: number,    -- N·m per wheel
	read brakeTorqueRear: number,
	read handbrakeTorque: number,
	read driveTorqueMax: number,      -- total N·m at the driven wheels (simple model)
	read forceHeightBlend: number,    -- 0 = contact patch, 1 = CG height (09-roblox-engine/04 §4.2)
	read substeps: number,            -- ≥ 4 (see 05-tests-and-validation.md)
	read wheels: { WheelConfig },
	read aero: AeroParams,
}

export type WheelState = {             -- mutable; mirrored to attributes
	omega: number,                     -- rad/s
	defX: number,                      -- longitudinal deflection u (m)
	defY: number,                      -- lateral deflection v (m)
	compression: number,               -- (m), visuals only
}

export type Controls = {
	throttle: number,                  -- 0..1
	brake: number,                     -- 0..1
	steer: number,                     -- -1..1 (positive = left)
	handbrake: boolean,
}

export type ChassisSnapshot = {
	cframe: CFrame,                    -- position in METERS (converted by adapter)
	velocity: Vector3,                 -- m/s
	angularVelocity: Vector3,          -- rad/s
	centerOfMass: Vector3,             -- m
}

export type Contact = {
	hit: boolean,
	distance: number,                  -- from mount point to wheel center (m)
	point: Vector3,                    -- contact point (m)
	normal: Vector3,                   -- unit vector
	groundVelocity: Vector3,           -- m/s (moving platforms)
	muScale: number,                   -- surface multiplier
	crrScale: number,
}

return {} -- ModuleScript must return a value; types are imported via `Types.X`
```

## Contract Table
| Module | Function | Input | Output | Allocates? |
|---|---|---|---|---|
| `Units` | `toMeters(v)`, `forceToRoblox(F)`, `torqueToRoblox(T)` | Vector3 | Vector3 | yes (Vector3) |
| `Tire/Relaxation` | `step(p, s, vx, vsx, vy, h)` | numbers | `sx, sy` | no |
| `Tire/Relaxation` | `clamp(p, s, fz, mu)` | | (mutates `s`) | no |
| `Tire/Brush` | `force(p, fz, muScale, sx, sy, vsx, vsy)` | numbers | `fx, fy, u` | no |
| `Sim/WheelStep` | `run(p, s, vx, vy, fz, muScale, crrScale, Td, Tb, dt, n)` | numbers | mean `fx, fy, sat` | no |
| `Suspension/Spring` | `force(p, compression, rate)` | numbers | `F` (N) | no |
| `Steering/Ackermann` | `wheelAngle(delta, L, t, k, side)` | numbers | rad | no |
| `Aero` | `force(p, rho, vFwd, vLeft)` | numbers | `fx, fy, liftF, liftR` | no |
| `Sim/VehicleStep` | `step(cfg, chassis, contacts, states, controls, dt)` | tables | `force: Vector3, torque: Vector3` (N, N·m, world) | Vector3 only |
