> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Suspension — Simulating Each Type (Pure Math in Luau)

> The version integrated into the modular architecture lives in [`10-luau-architecture/04-reference-code.md`](../10-luau-architecture/04-reference-code.md). This document holds the isolated per-type functions.

> The functions below are **pure math**: they take numbers and return forces. Hook them into your existing simulation loop (`PreSimulation` / sub-stepping). None has been tested inside Roblox Studio; unit-test each in isolation with known values before integrating.

### 6.1 Progressive Spring + Bump Stop + 4-Way Damper
```lua
--!strict
-- x: compression (m, >0 compresses), v: compression velocity (m/s, >0 compressing)
export type SpringParams = { k: number, kProg: number, bumpStart: number, kBump: number, bumpExp: number }
export type DamperParams = { cBumpLow: number, cBumpHigh: number, cRebLow: number, cRebHigh: number, vKnee: number }

local function springForce(x: number, p: SpringParams): number
	if x <= 0 then return 0 end -- wheel airborne / spring with zero preload
	local f = p.k * x + p.kProg * x * x
	local over = x - p.bumpStart
	if over > 0 then
		f += p.kBump * over ^ p.bumpExp -- bump stop (bumpExp ~2..3)
	end
	return f
end

-- Digressive curve: "low" slope up to vKnee, "high" slope above (continuous at the knee)
local function damperForce(v: number, p: DamperParams): number
	local a = math.abs(v)
	local cLow  = if v >= 0 then p.cBumpLow  else p.cRebLow
	local cHigh = if v >= 0 then p.cBumpHigh else p.cRebHigh
	local f = if a <= p.vKnee then cLow * a else cLow * p.vKnee + cHigh * (a - p.vKnee)
	return if v >= 0 then f else -f
end
```
Starting values (sedan, corner sprung mass 340 kg, 1.3 Hz, ζ ≈ 0.35 bump and 0.6 rebound): $k = 340(2\pi\cdot 1.3)^2 \approx 22.7$ kN/m; $c_{crit} = 2\sqrt{k\,m} \approx 5.55$ kN·s/m; `cBumpLow` ≈ 1,940, `cRebLow` ≈ 3,330; `cHigh` ≈ 40% of `cLow`; `vKnee` ≈ 0.1 m/s **[TEXTBOOK, tuning starting values]**.

### 6.2 Solid Axle (A1–A3): Real Coupling Between Both Wheels
```lua
--!strict
-- The axle becomes a 2-DOF body: center height (zc) and roll angle (theta).
-- Springs mount at spacing sSpring (not track width!) -> lower roll stiffness.
export type AxleState = { zc: number, vzc: number, theta: number, vtheta: number }
export type AxleParams = { mass: number, inertiaRoll: number, track: number, sSpring: number }

-- fL, fR: vertical tire->axle forces at each wheel (N, upward)
-- sL, sR: spring+damper chassis->axle forces on each side (N, downward on axle)
local function stepSolidAxle(st: AxleState, p: AxleParams, fL: number, fR: number, sL: number, sR: number, g: number, dt: number)
	local fz  = (fL + fR) - (sL + sR) - p.mass * g
	local mx  = (fR - fL) * (p.track * 0.5) - (sR - sL) * (p.sSpring * 0.5)
	st.vzc    += (fz / p.mass) * dt
	st.vtheta += (mx / p.inertiaRoll) * dt
	st.zc     += st.vzc * dt          -- semi-implicit Euler: stable with sub-stepping
	st.theta  += st.vtheta * dt
end
-- Each wheel position: zL = zc - theta*track/2 ; zR = zc + theta*track/2
-- Ground-relative camber of both wheels = ground slope (wheels always parallel to axle)
```
With a Panhard rod, add the lateral axle shift $\Delta y \approx L_p(1-\cos\beta)$; the axle roll center sits at the rod height.

### 6.3 Variable-Pressure Air Spring (Air Bag Suspension / Stance / Trucks)
```lua
--!strict
export type AirSpring = { p0: number, v0: number, area: number, n: number, targetP: number, fillRate: number }
local P_ATM = 101325

-- x: compression relative to design height (m). Absolute pressure via polytropic law.
local function airSpringForce(a: AirSpring, x: number): number
	local vol  = math.max(a.v0 - a.area * x, a.v0 * 0.05)
	local pAbs = (a.p0 + P_ATM) * (a.v0 / vol) ^ a.n
	return (pAbs - P_ATM) * a.area
end

-- Compressor/valve: moves p0 toward target (raises while driving, lowers when parked)
local function airSpringControl(a: AirSpring, dt: number)
	local dp = a.targetP - a.p0
	local step = a.fillRate * dt
	a.p0 += math.clamp(dp, -step, step)
end
```
Game behavior (`FLAG_DROP_SUSPENSION_WHEN_STOPPED`): `targetP = pDrive` if speed > ~1 m/s, otherwise `pParked`.

### 6.4 Lowrider Hydraulics (Position Actuator with Pump and Dump Valve)
```lua
--!strict
export type HydroCorner = { height: number, target: number, pumpSpeed: number, dumpSpeed: number }

-- Pump raises slowly (flow-limited); dump drops fast. No internal spring:
-- the tire provides the compliance. Hopping emerges by pulsing target in phase with body bounce.
local function stepHydro(h: HydroCorner, dt: number): number
	local d = h.target - h.height
	local rate = if d > 0 then h.pumpSpeed else h.dumpSpeed
	local move = math.clamp(d, -rate * dt, rate * dt)
	h.height += move
	return move / dt -- rod velocity (m/s): use to apply reaction impulse to the body
end
```
For the hop: apply the rod-extension reaction force $F = m_{\text{corner}}\cdot\Delta v/\Delta t$ to the body; when the car is already moving downward (correct phase), the sum exceeds static weight and the wheel leaves the ground.

### 6.5 Semi-Active Skyhook (MagneRide / CDC) in One Line
```lua
local function skyhookC(vBody: number, vRel: number, cMin: number, cMax: number): number
	return if vBody * vRel > 0 then cMax else cMin -- Karnopp 1974 / IFAC 2011 survey (SH-2)
end
```

### 6.6 Per-Type Matrix (What Changes in `VehicleConfig`)
| Type | L/R coupling | Camber vs. travel | Toe vs. travel | RC | Extra |
|---|---|---|---|---|---|
| MacPherson | ARB only | Table (weak) | Mild bump steer | Low, drops when lowered | Strut stiction |
| Double wishbone | ARB only | Table via FVSA | Designer-tunable | Medium | — |
| Multi-link | ARB only | Table | **Toe-in** on bump/$F_y$ (rear) | Medium | Compliance steer |
| Semi-trailing | ARB only | Table | **Toe varies** | Medium | Lift-off oversteer |
| Swing axle | ARB only | **Strong; jacking** | — | **High** | Lifts in corners |
| Twist-beam | Built-in ARB (high) | Intermediate | Mild | Medium | — |
| Solid axle (leaf) | **Full (2-DOF body)** | = ground | Roll steer | At spring height | Wind-up + friction |
| Solid axle 4-link | **Full** | = ground | — | Set by links | Anti-squat |
| Axle + Panhard | **Full** | = ground | — | Panhard height | **Shifts laterally** |
| Air ride | Follows geometry | Follows geometry | — | Varies with height | **$k(p)$** |
| Hydraulics | Follows geometry | — | — | — | **Position actuator** |
| Active | — | — | — | — | Actuator force / tilting |
