--!strict
-- Test-driver approach for the obstacle coasts (docs/specs/wheel-contact-edge-force.md §5.3,
-- "Entry approach"). From rest, a PI throttle tracks a speed reference that rises with constant
-- acceleration along the lane and reaches the target exactly at the release gate R, so the car is
-- still accelerating on a steady throttle when it is released. Below the clutch engagement speed
-- a near-zero throttle makes the drivetrain surge by about ±0.5 km/h, so the driver never holds a
-- constant speed there. After R the car coasts with zero throttle to the entry gate G. Every value
-- needed to judge the entry is recorded; a missed gate stays visible.

local RunService = game:GetService("RunService")

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local ObstacleLaneProbe = require(script.Parent.ObstacleLaneProbe)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)

type DriverBridge = DriveManeuvers.DriverBridge

local laneKmh, frontWheelZ = ObstacleLaneProbe.laneKmh, ObstacleLaneProbe.frontWheelZ

local FACE_Z_M = ObstacleTrackBuilder.FACE_Z_M

local ObstacleApproach = {}

ObstacleApproach.RELEASE_M = 3.0 -- R: front wheel centres before the face, throttle released
ObstacleApproach.GATE_M = 2.0 -- G: entry speed measured
ObstacleApproach.TIMEOUT_S = 15.0 -- from rest to G
ObstacleApproach.ENTRY_TOL_KMH = 1.0

local A_REF_MS2 = 0.3 -- reference acceleration (m/s^2)
local V_FLOOR_MS = 0.5 -- reference floor that starts the car from rest (m/s)
local LEAD_M = 0.0 -- rest position before the start of the ramp (m)

-- PI tracking: throttle per km/h of error, throttle per km/h*s of integrated error, throttle cap.
-- The integral grows only within I_BAND_KMH of the reference and below the cap (anti-windup) and
-- always unwinds when the car is faster than the reference.
local KP, KI, U_MAX, I_BAND_KMH = 0.05, 0.1, 0.4, 2.0
local TRACE_EVERY = 10 -- steps between "t:vRef:v:u" trace entries kept in the metrics

export type Entry = {
	targetKmh: number,
	startM: number,
	released: boolean,
	reached: boolean,
	releaseKmh: number,
	releaseM: number,
	gateKmh: number,
	elapsedS: number,
	holdSteps: number,
	coastSteps: number,
	trace: string,
}

local function rampM(targetKmh: number): number
	local vt = targetKmh / 3.6
	return vt * vt / (2 * A_REF_MS2)
end

-- Rest position of the front wheel centres before the face for `targetKmh` (m).
function ObstacleApproach.startM(targetKmh: number): number
	return ObstacleApproach.RELEASE_M + rampM(targetKmh) + LEAD_M
end

-- Reference speed (km/h) with `d` metres left to R: v^2 = v_t^2 - 2 a d, floored, capped.
function ObstacleApproach.referenceKmh(targetKmh: number, d: number): number
	local vt = targetKmh / 3.6
	local v = math.sqrt(math.max(vt * vt - 2 * A_REF_MS2 * math.max(d, 0), V_FLOOR_MS * V_FLOOR_MS))
	return math.min(v * 3.6, targetKmh)
end

-- Drives from rest to R, calls `onRelease`, coasts to G and returns the entry record. The car
-- must already be at rest `startM(targetKmh)` before the face.
function ObstacleApproach.drive(
	car: Model,
	bridge: DriverBridge,
	part: BasePart,
	targetKmh: number,
	onRelease: () -> ()
): Entry
	local t0 = os.clock()
	local deadline = t0 + ObstacleApproach.TIMEOUT_S
	local releaseZ = FACE_Z_M + ObstacleApproach.RELEASE_M
	local gateZ = FACE_Z_M + ObstacleApproach.GATE_M
	local startM = frontWheelZ(car) - FACE_Z_M
	local integral, last = 0, os.clock()
	local holdSteps, coastSteps = 0, 0
	local trace: { string } = {}
	while frontWheelZ(car) > releaseZ and os.clock() < deadline do
		local now = os.clock()
		local ref = ObstacleApproach.referenceKmh(targetKmh, frontWheelZ(car) - releaseZ)
		local v = laneKmh(part)
		local e = ref - v
		if e < 0 or (e <= I_BAND_KMH and KP * e + integral < U_MAX) then
			integral = math.clamp(integral + KI * e * (now - last), 0, U_MAX)
		end
		last = now
		local u = math.clamp(KP * e + integral, 0, U_MAX)
		bridge.setInput(u, 0, 0, false)
		holdSteps += 1
		if holdSteps % TRACE_EVERY == 0 then
			table.insert(trace, string.format("%.2f:%.2f:%.2f:%.3f", now - t0, ref, v, u))
		end
		RunService.Heartbeat:Wait()
	end
	local released = os.clock() < deadline
	local releaseKmh = laneKmh(part)
	local releaseM = frontWheelZ(car) - FACE_Z_M
	bridge.setInput(0, 0, 0, false)
	onRelease()
	while frontWheelZ(car) > gateZ and os.clock() < deadline do
		coastSteps += 1
		RunService.Heartbeat:Wait()
	end
	return {
		targetKmh = targetKmh,
		startM = startM,
		released = released,
		reached = released and os.clock() < deadline,
		releaseKmh = releaseKmh,
		releaseM = releaseM,
		gateKmh = laneKmh(part),
		elapsedS = os.clock() - t0,
		holdSteps = holdSteps,
		coastSteps = coastSteps,
		trace = table.concat(trace, " "),
	}
end

-- True when the entry reached G in time with v_G within the ±1 km/h limit.
function ObstacleApproach.valid(entry: Entry): boolean
	return entry.reached
		and math.abs(entry.gateKmh - entry.targetKmh) <= ObstacleApproach.ENTRY_TOL_KMH
end

function ObstacleApproach.describe(entry: Entry): string
	return string.format(
		"target=%.0f start=%.2fm release=%.2fkm/h@%.2fm gate=%.2fkm/h t=%.2fs hold=%d coast=%d%s",
		entry.targetKmh,
		entry.startM,
		entry.releaseKmh,
		entry.releaseM,
		entry.gateKmh,
		entry.elapsedS,
		entry.holdSteps,
		entry.coastSteps,
		if not entry.released then " TIMEOUT@R" elseif not entry.reached then " TIMEOUT@G" else ""
	)
end

return table.freeze(ObstacleApproach)
