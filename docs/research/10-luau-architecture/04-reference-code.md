> 📁 Research base — [index](../README.md) · Luau Architecture

# 4. Reference Code (Typed, Modular Luau)

> ⚠️ **Status:** no block on this page has been executed in Roblox Studio. The logic in `Relaxation` + `Brush` + `WheelStep` is the **same** logic executed in a JavaScript copy during this research, with results in `05-tests-and-validation.md`. The Roblox APIs used were checked in the documentation on December 18, 2026 (`09-roblox-engine/02`).
> Contracts and types: `03-module-contracts.md`.

## Core/Units
```lua
--!strict
-- Core/Units: ONLY module containing Roblox ↔ SI conversions. Source: create.roblox.com/docs/physics/units
local Units = {}

Units.METERS_PER_STUD = 0.28
Units.KG_PER_RMU = 21.952
local NEWTON_PER_ROWTON = 21.952 * 0.28          -- 1 RMU·stud/s² = 6.14656 N
local NM_PER_ROWTON_STUD = NEWTON_PER_ROWTON * 0.28 -- 1.72104 N·m

function Units.toMeters(v: Vector3): Vector3 -- stud → m (and stud/s → m/s)
	return v * 0.28
end

function Units.toStuds(v: Vector3): Vector3
	return v / 0.28
end

function Units.cframeToMeters(cf: CFrame): CFrame
	return cf.Rotation + cf.Position * 0.28
end

function Units.forceToRoblox(forceN: Vector3): Vector3
	return forceN / NEWTON_PER_ROWTON
end

function Units.torqueToRoblox(torqueNm: Vector3): Vector3
	return torqueNm / NM_PER_ROWTON_STUD
end

function Units.massToKg(rmu: number): number
	return rmu * 21.952
end

return table.freeze(Units)
```

## Core/MathX
```lua
--!strict
--!native
local MathX = {}

function MathX.smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

function MathX.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

return table.freeze(MathX)
```

## Tire/Relaxation — carcass deflection (04-tires/06)
```lua
--!strict
--!native
local Types = require("../Core/Types")
type TireParams = Types.TireParams
type WheelState = Types.WheelState

local Relaxation = {}

-- Implicit Euler of u' = -Vsx - |Vx|/σ·u (same for v). Stable for any h.
-- vsx = Vx - Ω·Re (m/s); vy = lateral contact velocity (m/s).
-- Returns effective slips: sx (≈ κ) and sy (≈ tan α).
function Relaxation.step(p: TireParams, s: WheelState, vx: number, vsx: number, vy: number, h: number): (number, number)
	local absVx = math.abs(vx)
	s.defX = (s.defX - vsx * h) / (1 + absVx * h / p.relaxX)
	s.defY = (s.defY - vy * h) / (1 + absVx * h / p.relaxY)
	return s.defX / p.relaxX, s.defY / p.relaxY
end

-- Clamps deflection to the brush-model saturation point (3·μ·Fz), 04-tires/06 §6.4.
function Relaxation.clamp(p: TireParams, s: WheelState, fz: number, mu: number)
	local fx = p.slipStiffnessX * s.defX / p.relaxX
	local fy = p.corneringStiffness * s.defY / p.relaxY
	local n = math.sqrt(fx * fx + fy * fy)
	local limit = 3 * mu * fz
	if n > limit then
		local k = limit / n
		s.defX *= k
		s.defY *= k
	end
end

return table.freeze(Relaxation)
```

## Tire/Brush — combined force (04-tires/03 §3.2 and 04 §4.4)
```lua
--!strict
--!native
local Types = require("../Core/Types")
local MathX = require("../Core/MathX")
type TireParams = Types.TireParams

local Brush = {}

-- Effective μ with load sensitivity (linear MF form, with a safety floor).
function Brush.mu(p: TireParams, fz: number, muScale: number): number
	local dfz = (fz - p.nominalLoad) / p.nominalLoad
	return p.muPeak * math.max(0.3, 1 + p.loadSensitivity * dfz) * muScale
end

-- sx, sy: effective slips (from Relaxation). vsx, vsy: slip velocity (m/s).
-- Returns fx, fy (N, wheel frame: x forward, y left) and u (= saturation; ≥ 1 means full sliding).
function Brush.force(p: TireParams, fz: number, muScale: number, sx: number, sy: number, vsx: number, vsy: number): (number, number, number)
	if fz <= 0 then
		return 0, 0, 0
	end
	local mu0 = Brush.mu(p, fz, muScale)
	local fxLin = p.slipStiffnessX * sx
	local fyLin = p.corneringStiffness * sy
	local fLin = math.sqrt(fxLin * fxLin + fyLin * fyLin)
	if fLin < 1e-9 then
		return 0, 0, 0
	end
	local u = fLin / (3 * mu0 * fz)
	local slide = MathX.smoothstep(0, 1, u)
	local mu = mu0 + (mu0 * p.muSlideRatio - mu0) * slide
	local w = 1 - math.min(u, 1)
	local f = mu * fz * (1 - w * w * w)

	-- direction: elastic in adhesion → opposite slip velocity in full sliding
	local dx, dy = fxLin / fLin, fyLin / fLin
	local vs = math.sqrt(vsx * vsx + vsy * vsy)
	if vs > 1e-3 then
		dx += (-vsx / vs - dx) * slide
		dy += (-vsy / vs - dy) * slide
		local n = math.sqrt(dx * dx + dy * dy)
		if n > 1e-9 then
			dx /= n
			dy /= n
		end
	end
	return f * dx, f * dy, u
end

return table.freeze(Brush)
```

## Sim/WheelStep — wheel + tire with substeps
```lua
--!strict
--!native
local Types = require("../Core/Types")
local MathX = require("../Core/MathX")
local Relaxation = require("../Tire/Relaxation")
local Brush = require("../Tire/Brush")
type TireParams = Types.TireParams
type WheelState = Types.WheelState

local WheelStep = {}

-- Friction torques (brake, rolling resistance) never reverse spin: they stop at zero.
local function integrateOmega(inertia: number, omega: number, torque: number, frictionTorque: number, h: number): number
	local w1 = omega + torque / inertia * h
	local cap = frictionTorque / inertia * h
	if math.abs(w1) <= cap then
		return 0
	end
	return w1 - math.sign(w1) * cap
end

-- vx, vy: contact velocity in the wheel frame (m/s), constant across the step.
-- Returns the AVERAGE force over the step (N) and peak saturation.
function WheelStep.run(
	p: TireParams, s: WheelState,
	vx: number, vy: number, fz: number,
	muScale: number, crrScale: number,
	driveTorque: number, brakeTorque: number,
	dt: number, substeps: number
): (number, number, number)
	local h = dt / substeps
	if fz <= 0 then -- airborne wheel: spins freely, carcass relaxes
		for _ = 1, substeps do
			s.omega = integrateOmega(p.wheelInertia, s.omega, driveTorque, brakeTorque, h)
		end
		s.defX, s.defY = 0, 0
		return 0, 0, 0
	end

	local re = p.radius - (fz / p.verticalStiffness) / 3 -- effective radius ≈ R0 − δ/3
	local mu0 = Brush.mu(p, fz, muScale)
	local limit = mu0 * fz
	local lowSpeed = 1 - MathX.smoothstep(p.lowSpeedFadeStart, p.lowSpeedFadeEnd, math.abs(vx))
	local rollingTorque = p.rollingResistance * crrScale * fz * re
	local sumFx, sumFy, maxSat = 0, 0, 0

	for _ = 1, substeps do
		local vsx = vx - s.omega * re
		local sx, sy = Relaxation.step(p, s, vx, vsx, vy, h)
		local fx, fy, u = Brush.force(p, fz, muScale, sx, sy, vsx, vy)
		if lowSpeed > 0 then
			fx -= p.lowSpeedDamping * vsx * lowSpeed
			fy -= p.lowSpeedDamping * vy * lowSpeed
		end
		-- clamp TOTAL force (without this, damping exceeds friction: bug found in testing)
		local fn = math.sqrt(fx * fx + fy * fy)
		if fn > limit then
			local k = limit / fn
			fx *= k
			fy *= k
		end
		Relaxation.clamp(p, s, fz, mu0)
		s.omega = integrateOmega(p.wheelInertia, s.omega, driveTorque - fx * re, brakeTorque + rollingTorque, h)
		sumFx += fx
		sumFy += fy
		if u > maxSat then
			maxSat = u
		end
	end
	return sumFx / substeps, sumFy / substeps, maxSat
end

return table.freeze(WheelStep)
```

## Suspension/Spring — spring + bilinear damper + bump stop
```lua
--!strict
--!native
local Types = require("../Core/Types")
type SuspensionParams = Types.SuspensionParams

local Spring = {}

-- compression (m, 0 = extended), rate (m/s, >0 compressing). Returns force ≥ 0 (N).
function Spring.force(p: SuspensionParams, compression: number, rate: number): number
	if compression <= 0 then
		return 0
	end
	local c = if rate > 0 then p.bumpDamping else p.reboundDamping
	local absRate = math.abs(rate)
	local damper = if absRate <= p.damperKnee
		then c * rate
		else math.sign(rate) * c * (p.damperKnee + (absRate - p.damperKnee) * p.highSpeedRatio)
	local into = compression - (p.travel - p.bumpStopRange)
	local bumpStop = if into > 0 then p.bumpStopStiffness * into * into else 0
	return math.max(0, p.preload + p.stiffness * compression + damper + bumpStop)
end

return table.freeze(Spring)
```

## Steering/Ackermann
```lua
--!strict
--!native
local Ackermann = {}

-- delta: mean steer angle (rad, >0 left). side: +1 left / -1 right. k: 0..1.
function Ackermann.wheelAngle(delta: number, wheelbase: number, track: number, k: number, side: number): number
	local a = math.abs(delta)
	if a < 1e-6 then
		return delta
	end
	local radius = wheelbase / math.tan(a)
	local isInner = side * math.sign(delta) > 0
	local ideal = if isInner
		then math.atan(wheelbase / (radius - track / 2))
		else math.atan(wheelbase / (radius + track / 2))
	return math.sign(delta) * (a + (ideal - a) * k)
end

return table.freeze(Ackermann)
```

## Aero/Aero
```lua
--!strict
--!native
local Types = require("../Core/Types")
type AeroParams = Types.AeroParams

local Aero = {}

-- vFwd, vLeft: car velocity RELATIVE TO AIR in chassis frame (m/s). rho in kg/m³.
-- Returns: fx, fy (N, chassis frame) and front/rear lift (N, + upward).
function Aero.force(p: AeroParams, rho: number, vFwd: number, vLeft: number, draftFactor: number): (number, number, number, number)
	local q = 0.5 * rho
	local speed = math.sqrt(vFwd * vFwd + vLeft * vLeft)
	local dragArea = p.dragArea * (1 - draftFactor)
	local fx = -q * dragArea * speed * vFwd
	local fy = -q * p.sideArea * math.abs(vLeft) * vLeft
	local q2 = q * vFwd * vFwd
	return fx, fy, q2 * p.liftAreaFront, q2 * p.liftAreaRear
end

return table.freeze(Aero)
```

## Sim/VehicleStep — pure orchestration (SI, world frame)
```lua
--!strict
--!native
local Types = require("../Core/Types")
local WheelStep = require("./WheelStep")
local Spring = require("../Suspension/Spring")
local Ackermann = require("../Steering/Ackermann")
local Aero = require("../Aero/Aero")
type VehicleConfig = Types.VehicleConfig
type WheelState = Types.WheelState
type Contact = Types.Contact
type Controls = Types.Controls
type ChassisSnapshot = Types.ChassisSnapshot

local VehicleStep = {}

local AIR_DENSITY = 1.225 -- kg/m³ (ISA)

-- Returns total force and torque (N, N·m) in the WORLD frame, torque about the CG.
function VehicleStep.step(
	cfg: VehicleConfig, chassis: ChassisSnapshot,
	contacts: { Contact }, states: { WheelState },
	controls: Controls, dt: number, windMps: Vector3
): (Vector3, Vector3)
	local cf = chassis.cframe
	local up = cf.UpVector
	local com = chassis.centerOfMass
	local totalF = Vector3.zero
	local totalT = Vector3.zero

	-- 1) compressions (for the anti-roll bar) and loads
	local wheels = cfg.wheels
	local compressions = table.create(#wheels, 0) :: { number }
	for i, w in wheels do
		local c = contacts[i]
		compressions[i] = if c.hit then math.max(0, w.suspension.restLength - c.distance) else 0
		states[i].compression = compressions[i]
	end

	local delta = controls.steer * cfg.maxSteer
	local drivenCount = 0
	for _, w in wheels do
		if w.driven then
			drivenCount += 1
		end
	end
	local drivePerWheel = if drivenCount > 0 then controls.throttle * cfg.driveTorqueMax / drivenCount else 0

	for i, w in wheels do
		local c = contacts[i]
		local s = states[i]
		local brake = controls.brake * (if w.axle == 1 then cfg.brakeTorqueFront else cfg.brakeTorqueRear)
		if controls.handbrake and w.handbrake then
			brake += cfg.handbrakeTorque
		end
		local drive = if w.driven then drivePerWheel else 0

		if not c.hit then
			WheelStep.run(w.tire, s, 0, 0, 0, 1, 1, drive, brake, dt, cfg.substeps)
			continue
		end

		-- 2) suspension: compression velocity from mount-point velocity (stateless → rollback-friendly)
		local mountWorld = cf:PointToWorldSpace(w.mountLocal)
		local vMount = chassis.velocity + chassis.angularVelocity:Cross(mountWorld - com)
		local rate = -(vMount - c.groundVelocity):Dot(c.normal)
		local fz = Spring.force(w.suspension, compressions[i], rate)
		-- anti-roll bar: left/right pair on the same axle
		local arb = if w.axle == 1 then cfg.antiRollFront else cfg.antiRollRear
		for j, other in wheels do
			if j ~= i and other.axle == w.axle then
				fz += arb * (compressions[i] - compressions[j])
			end
		end
		fz = math.max(fz, 0)

		-- 3) wheel frame on the ground plane
		local steer = if w.steerable then Ackermann.wheelAngle(delta, cfg.wheelbase, cfg.track, cfg.ackermann, w.side) else 0
		local fwd = CFrame.fromAxisAngle(up, steer):VectorToWorldSpace(cf.LookVector)
		fwd = fwd - c.normal * fwd:Dot(c.normal)
		if fwd.Magnitude < 1e-6 then
			continue
		end
		fwd = fwd.Unit
		local left = c.normal:Cross(fwd) -- normal × forward = left (Roblox axes)

		-- 4) tire
		local vPoint = chassis.velocity + chassis.angularVelocity:Cross(c.point - com) - c.groundVelocity
		local fx, fy = WheelStep.run(w.tire, s, vPoint:Dot(fwd), vPoint:Dot(left), fz, c.muScale, c.crrScale, drive, brake, dt, cfg.substeps)

		-- 5) accumulate: force at contact, optionally raised (09-roblox-engine/04 §4.2)
		local f = c.normal * fz + fwd * fx + left * fy
		local lever = c.point:Lerp(com, cfg.forceHeightBlend) - com
		totalF += f
		totalT += lever:Cross(f)
	end

	-- 6) aerodynamics (chassis frame → world)
	local vAir = chassis.velocity - windMps
	local vFwd = vAir:Dot(cf.LookVector)
	local vLeft = vAir:Dot(-cf.RightVector)
	local ax, ay, liftF, liftR = Aero.force(cfg.aero, AIR_DENSITY, vFwd, vLeft, 0)
	totalF += cf.LookVector * ax - cf.RightVector * ay
	local front = cf:PointToWorldSpace(Vector3.new(0, 0, -cfg.wheelbase / 2)) -- approximation: axles symmetric about center
	local rear = cf:PointToWorldSpace(Vector3.new(0, 0, cfg.wheelbase / 2))
	totalF += up * (liftF + liftR)
	totalT += (front - com):Cross(up * liftF) + (rear - com):Cross(up * liftR)

	return totalF, totalT
end

return table.freeze(VehicleStep)
```
> Stated simplifications: drive torque split equally (equivalent to a locked differential without coupling; replace with `Powertrain/*` from `07-powertrain`); no ABS/TCS/ESC (`08-brakes-and-electronics`); aerodynamic axle locations approximated about the geometric center.

## Adapters/WorldQuery — Spherecast contact
```lua
--!strict
local Types = require("../Core/Types")
local Units = require("../Core/Units")
local Surfaces = require("../Tire/Surfaces")
type Contact = Types.Contact
type WheelConfig = Types.WheelConfig

local WorldQuery = {}

-- rootCFrame in STUDS (directly from Roblox). Output in SI.
function WorldQuery.cast(workspace: WorldRoot, rootCFrame: CFrame, w: WheelConfig, params: RaycastParams, out: Contact)
	local mountStuds = rootCFrame:PointToWorldSpace(w.mountLocal / Units.METERS_PER_STUD)
	local radiusStuds = w.tire.radius / Units.METERS_PER_STUD
	local lengthStuds = w.suspension.restLength / Units.METERS_PER_STUD
	local down = -rootCFrame.UpVector
	local result = workspace:Spherecast(mountStuds, radiusStuds, down * lengthStuds, params)
	if result then
		out.hit = true
		out.distance = result.Distance * Units.METERS_PER_STUD -- sphere center travel = wheel center
		out.point = result.Position * Units.METERS_PER_STUD
		out.normal = result.Normal
		out.groundVelocity = Units.toMeters(result.Instance:GetVelocityAtPosition(result.Position))
		local mu, crr = Surfaces.lookup(result.Material)
		out.muScale, out.crrScale = mu, crr
	else
		out.hit = false
	end
end

return table.freeze(WorldQuery)
```
> `Terrain` is also a `BasePart`, so `GetVelocityAtPosition` works and returns zero. **Confirm in Studio** that `Spherecast` on Terrain returns `Instance = Terrain` (expected from the `RaycastResult` docs).

## Simulation — the loop (ModuleScript started on both client and server)
```lua
--!strict
-- ReplicatedStorage/Vehicle/Simulation. Official pattern: 09-roblox-engine/03 §3.2.
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Types = require("./Core/Types")
local Units = require("./Core/Units")
local VehicleStep = require("./Sim/VehicleStep")
local WorldQuery = require("./Adapters/WorldQuery")
local StateStore = require("./Adapters/StateStore")
local Controls = require("./Adapters/Controls")

type VehicleConfig = Types.VehicleConfig

type Runtime = {
	model: Model,
	root: BasePart,
	force: VectorForce,
	torque: Torque,
	config: VehicleConfig,
	attachments: { Attachment },
	states: { Types.WheelState },
	contacts: { Types.Contact },
	params: RaycastParams,
}

local Simulation = {}
local vehicles: { Runtime } = {} -- list maintained OUTSIDE the simulation (tag events)

local function stepVehicle(v: Runtime, dt: number)
	local root = v.root
	local cfStuds = root.CFrame
	local chassis: Types.ChassisSnapshot = {
		cframe = Units.cframeToMeters(cfStuds),
		velocity = Units.toMeters(root.AssemblyLinearVelocity),
		angularVelocity = root.AssemblyAngularVelocity,
		centerOfMass = Units.toMeters(root.AssemblyCenterOfMass),
	}
	for i, w in v.config.wheels do
		StateStore.read(v.attachments[i], v.states[i])
		WorldQuery.cast(workspace, cfStuds, w, v.params, v.contacts[i])
	end
	local controls = Controls.read(v.model)
	local wind = Units.toMeters(workspace.GlobalWind)
	local forceN, torqueNm = VehicleStep.step(v.config, chassis, v.contacts, v.states, controls, dt, wind)
	v.force.Force = Units.forceToRoblox(forceN)
	v.torque.Torque = Units.torqueToRoblox(torqueNm)
	for i in v.config.wheels do
		StateStore.write(v.attachments[i], v.states[i])
	end
end

function Simulation.Initialize()
	-- vehicle registration/removal via tags stays outside the simulation (see note below)
	RunService:BindToSimulation(function(dt: number)
		for _, v in vehicles do -- array: deterministic order
			stepVehicle(v, dt)
		end
	end)
end

return Simulation
```
> **Loop notes:**
> - Allocating `chassis` per step is acceptable (1 table per car). If the profiler flags it, switch to pre-allocated fields on `Runtime`.
> - Gravity does **not** enter here. If you choose option C from `00-methodology/units-and-conventions.md`, add `up_world * m * (g_world - 9.81)` to `forceN` before converting.
> - `Adapters/Controls`, `Adapters/StateStore`, and `Tire/Surfaces` are trivial: `InputAction:GetState()` → `Controls`; `GetAttribute`/`SetAttribute` for `Omega`, `DefX`, `DefY`, `Compression`; lookup table `Enum.Material → (μ, Crr)` from `04-tires/07` §7.2. **Confirm** where each player's `InputAction` objects live in the Input Action System so you read the driver's inputs for that car.
> - Populating `vehicles` (via `CollectionService:GetInstanceAddedSignal("Vehicle")`) and constructing `Runtime` are omitted from the snippet: write them **outside** the callback, because creating and destroying instances have specific simulation rules (`09-roblox-engine/02`).

## Config/Presets/Sedan (numbers from this research base)
```lua
--!strict
local Types = require("../../Core/Types")

local tire: Types.TireParams = table.freeze({
	radius = 0.344, rimRadius = 0.2286, verticalStiffness = 280835, -- Chrono Sedan PAC2002 (04-tires/01)
	slipStiffnessX = 114000, corneringStiffness = 77000,             -- computed from the .tir in v3 with LFZO = 0.81 (04-tires/03, 19)
	muPeak = 1.07, muSlideRatio = 0.80, loadSensitivity = -0.22,     -- mean μy/μx and post-peak drop at 4,850 N (04-tires/03, 05)
	nominalLoad = 4850, relaxX = 1.00, relaxY = 0.54,                -- PTX1..3 / PTY1..2 with LFZO = 0.81 (04-tires/06)
	rollingResistance = 0.010, wheelInertia = 1.0,
	lowSpeedDamping = 7300, lowSpeedFadeStart = 1, lowSpeedFadeEnd = 3, -- 04-tires/06 §6.5
})

local suspension: Types.SuspensionParams = table.freeze({
	restLength = 0.35, travel = 0.22, stiffness = 30000, preload = 0,  -- 1.5 Hz per corner (02-mass-weight-inertia/01 §1.6)
	bumpDamping = 1800, reboundDamping = 3200, damperKnee = 0.15, highSpeedRatio = 0.4, -- [INFERENCE]
	bumpStopRange = 0.03, bumpStopStiffness = 1.0e7,
})

local function wheel(name: string, x: number, z: number, side: number, axle: number): Types.WheelConfig
	return table.freeze({
		name = name, mountLocal = Vector3.new(x, 0, z), side = side, axle = axle,
		steerable = axle == 1, driven = axle == 2, handbrake = axle == 2,
		tire = tire, suspension = suspension,
	})
end

-- CG 1.20 m behind the front axle (02-mass-weight-inertia/01 §1.3); -Z is forward in Roblox.
return table.freeze({
	massKg = 1500, wheelbase = 2.70, track = 1.55, ackermann = 0.6, maxSteer = math.rad(35),
	antiRollFront = 20000, antiRollRear = 12000,
	brakeTorqueFront = 1700, brakeTorqueRear = 730, handbrakeTorque = 2500, -- 08-brakes-and-electronics/01 §1.1
	driveTorqueMax = 3000, forceHeightBlend = 0.3, substeps = 4,
	wheels = {
		wheel("Wheel_FL", -0.775, -1.20, 1, 1), wheel("Wheel_FR", 0.775, -1.20, -1, 1),
		wheel("Wheel_RL", -0.775, 1.50, 1, 2), wheel("Wheel_RR", 0.775, 1.50, -1, 2),
	},
	aero = table.freeze({ dragArea = 0.66, sideArea = 2.0, liftAreaFront = 0.11, liftAreaRear = 0.22 }),
} :: Types.VehicleConfig)
```
> `mountLocal` is relative to the **center of the root part**. If the root is not at the CG, adjust the Z offsets so that $a$ = 1.20 m and $b$ = 1.50 m are measured from `AssemblyCenterOfMass`.
