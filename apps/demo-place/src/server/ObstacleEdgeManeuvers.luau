--!strict
-- Obstacle-edge scenarios (docs/specs/wheel-contact-edge-force.md §5.3). Every run needs evidence
-- that the car met the obstacle (a corner Supported or Blocked on it for >= 3 frames, or the
-- collision hull within 0.05 m of its face). Coasts compare the signed lane speed at matched
-- distance past gate G (front wheels 2.0 m before the face) with a flat control entered the same
-- way, and allow at most 1 N*m*s of positive drive torque impulse while coasting.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local ObstacleLaneProbe = require(script.Parent.ObstacleLaneProbe)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)
local PhysicsAuditor = require(script.Parent.PhysicsAuditor)
local VirtualDriverBridge = require(script.Parent.VirtualDriverBridge)

local refPart, laneKmh = ObstacleLaneProbe.refPart, ObstacleLaneProbe.laneKmh
local frontWheelZ, hullGapM = ObstacleLaneProbe.frontWheelZ, ObstacleLaneProbe.hullGapM
local placeBeforeFace = ObstacleLaneProbe.placeBeforeFace

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge
type ContactMetrics = VirtualDriverBridge.ContactMetrics
type Sample = { d: number, v: number }

local GATE_M = 2.0
local FACE_Z_M = ObstacleTrackBuilder.FACE_Z_M
local EMPTY_CONTACT: ContactMetrics = {
	frames = 0,
	supportedSteps = 0,
	blockedSteps = 0,
	airborneSteps = 0,
	peakObstacleLoadN = 0,
	minGroundedLoadN = 0,
	positiveDriveImpulseNms = 0,
	peakDriveTorqueNm = 0,
}

local ObstacleEdgeManeuvers = {}
local controls: { [number]: { gateKmh: number, samples: { Sample } } } = {}

function ObstacleEdgeManeuvers.edgeRest(car: Model, bridge: DriverBridge): ScenarioResult
	-- Fixture A in the world: front wheel centres 0.16 m before the 0.20 m step face.
	placeBeforeFace(car, bridge, "EdgeStep20Pad", 0.16)
	bridge.setInput(0, 0, 0, false)
	task.wait(0.3)
	local part = refPart(car)
	local start = part.Position
	local maxDrift, peakKmh = 0, 0
	bridge.startContactAudit("EdgeStep20")
	local t0 = os.clock()
	while os.clock() - t0 < 3.0 do
		RunService.Heartbeat:Wait()
		local d = part.Position - start
		maxDrift = math.max(maxDrift, Units.studsToMeters(Vector3.new(d.X, 0, d.Z).Magnitude))
		local _, h = laneKmh(part)
		peakKmh = math.max(peakKmh, h)
	end
	local c = bridge.stopContactAudit() or EMPTY_CONTACT
	bridge.clearInput()
	local touched = c.supportedSteps >= 3 and c.peakObstacleLoadN > 0
	local passed = touched
		and maxDrift <= 0.05
		and peakKmh <= 0.5
		and c.positiveDriveImpulseNms <= 1
	return {
		name = "ObstacleEdgeRest",
		passed = passed,
		details = string.format(
			"drift=%.3fm peak=%.2fkm/h edgeSupported=%d edgeLoad=%.0fN drive=%.2fN*m*s",
			maxDrift,
			peakKmh,
			c.supportedSteps,
			c.peakObstacleLoadN,
			c.positiveDriveImpulseNms
		),
		metrics = { driftMeters = maxDrift, peakKmh = peakKmh, contact = c },
	}
end

-- Holds `targetKmh` until 1 m before G, coasts, then samples for 5 s from G.
local function coastRun(
	car: Model,
	bridge: DriverBridge,
	padName: string,
	targetKmh: number,
	obstacle: string
)
	placeBeforeFace(car, bridge, padName, 8.0)
	bridge.setInput(0, 0, 0, false)
	local part = refPart(car)
	local gateZ = FACE_Z_M + GATE_M
	local deadline = os.clock() + 10
	while frontWheelZ(car) > gateZ + 1.0 and os.clock() < deadline do
		local _, h = laneKmh(part)
		-- Proportional hold (no overshoot past the target): 0.08 throttle per km/h of error.
		bridge.setInput(math.clamp(0.08 * (targetKmh - h), 0, 0.3), 0, 0, false)
		RunService.Heartbeat:Wait()
	end
	bridge.setInput(0, 0, 0, false)
	bridge.startContactAudit(obstacle)
	while frontWheelZ(car) > gateZ and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	local gateKmh = laneKmh(part)
	local reached = os.clock() < deadline
	local stopAudit = PhysicsAuditor.start(car)
	local samples: { Sample } = {}
	local peakAbs, minGap = 0, math.huge
	local t0 = os.clock()
	while os.clock() - t0 < 5.0 do
		RunService.Heartbeat:Wait()
		local v, h = laneKmh(part)
		table.insert(samples, { d = gateZ - frontWheelZ(car), v = v })
		peakAbs = math.max(peakAbs, h)
		minGap = math.min(minGap, hullGapM(car))
	end
	local contact = bridge.stopContactAudit() or EMPTY_CONTACT
	bridge.clearInput()
	return {
		reached = reached,
		gateKmh = gateKmh,
		samples = samples,
		peakAbs = peakAbs,
		minGap = minGap,
		contact = contact,
		report = stopAudit(),
	}
end

-- Flat-lane control speed (km/h) at distance `d` past G, held at the control's end values outside
-- its range; nil without samples.
local function controlAt(samples: { Sample }, d: number): number?
	local n = #samples
	if n == 0 then
		return nil
	elseif d <= samples[1].d then
		return samples[1].v
	elseif d >= samples[n].d then
		return samples[n].v
	end
	for i = 2, n do
		local a, b = samples[i - 1], samples[i]
		if b.d >= d and a.d <= d then
			local k = if b.d > a.d then (d - a.d) / (b.d - a.d) else 0
			return a.v + (b.v - a.v) * k
		end
	end
	return nil
end

local function getControl(car: Model, bridge: DriverBridge, targetKmh: number)
	local ctl = controls[targetKmh]
	if ctl == nil then
		local run = coastRun(car, bridge, "EdgeFlatPad", targetKmh, "EdgeFlat")
		ctl = { gateKmh = run.gateKmh, samples = run.samples }
		controls[targetKmh] = ctl
	end
	return ctl
end

local function coastInto(
	car: Model,
	bridge: DriverBridge,
	name: string,
	lane: string,
	targetKmh: number,
	tolKmh: number,
	maxHeightGainM: number
): ScenarioResult
	local ctl = getControl(car, bridge, targetKmh)
	local run = coastRun(car, bridge, lane .. "Pad", targetKmh, lane)
	local c, report = run.contact, run.report
	-- Worst excess of the signed speed over the flat control at matched distance, with the
	-- control's kinetic-energy loss shifted to this run's entry speed:
	-- v_pred(d)^2 = v_G^2 + v_ctl(d)^2 - v_ctl,G^2 (equal entry conditions in energy terms).
	local excess = -math.huge
	for _, s in run.samples do
		local ref = controlAt(ctl.samples, s.d) or ctl.gateKmh
		local predSq = run.gateKmh ^ 2 + math.max(ref, 0) ^ 2 - ctl.gateKmh ^ 2
		excess = math.max(excess, s.v - math.sqrt(math.max(predSq, 0)))
	end
	local isWall = lane == "EdgeWall"
	local touched = if isWall
		then c.blockedSteps >= 3 or run.minGap <= 0.05
		else c.supportedSteps >= 3 and c.peakObstacleLoadN > 0
	local passed = run.reached
		and touched
		and not report.nanDetected
		and math.abs(run.gateKmh - targetKmh) <= 1.0
		and excess <= tolKmh
		and run.peakAbs <= run.gateKmh + tolKmh
		and c.positiveDriveImpulseNms <= 1
		and report.maxHeightGainM <= maxHeightGainM
		and report.minUpY > 0.90
		and (not isWall or c.supportedSteps == 0)
	return {
		name = name,
		passed = passed,
		details = string.format(
			"gate=%.2fkm/h ctlGate=%.2fkm/h peak=%.2fkm/h overCtl=%.2fkm/h supported=%d blocked=%d "
				.. "airborne=%d obstacleLoad=%.0fN hullGap=%.3fm drive=%.2fN*m*s maxH=%.2fm minUpY=%.3f",
			run.gateKmh,
			ctl.gateKmh,
			run.peakAbs,
			excess,
			c.supportedSteps,
			c.blockedSteps,
			c.airborneSteps,
			c.peakObstacleLoadN,
			run.minGap,
			c.positiveDriveImpulseNms,
			report.maxHeightGainM,
			report.minUpY
		),
		metrics = { contact = c, audit = report, gateKmh = run.gateKmh, overControlKmh = excess },
	}
end

function ObstacleEdgeManeuvers.flatCoastControl(car: Model, bridge: DriverBridge): ScenarioResult
	local parts, passed = {}, true
	for _, target in { 5, 6, 10 } do
		controls[target] = nil
		local ctl = getControl(car, bridge, target)
		local last = ctl.samples[#ctl.samples]
		local ok = math.abs(ctl.gateKmh - target) <= 1.0
			and last ~= nil
			and last.v <= ctl.gateKmh + 0.3
		passed = passed and ok
		table.insert(
			parts,
			string.format("%d:gate=%.2f end=%.2f", target, ctl.gateKmh, if last then last.v else -1)
		)
	end
	return { name = "FlatCoastControl", passed = passed, details = table.concat(parts, " ") }
end

function ObstacleEdgeManeuvers.stepCoastLowSpeed(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleStepCoastLowSpeed", "EdgeStep20", 6, 0.5, 0.85)
end

function ObstacleEdgeManeuvers.tallStepCoast(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleTallStepCoast", "EdgeStep30", 10, 0.5, 0.85)
end

function ObstacleEdgeManeuvers.wallCoast(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleWallCoast", "EdgeWall", 5, 0.3, 0.10)
end

return table.freeze(ObstacleEdgeManeuvers)
