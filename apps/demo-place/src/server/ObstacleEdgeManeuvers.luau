--!strict
-- Obstacle-edge scenarios (docs/specs/wheel-contact-edge-force.md §5.3): a car resting against a
-- step edge must not move, and a car coasting into a step or a wall must never leave faster
-- than it entered the entry gate G (front wheels 2.0 m before the face).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)
local PhysicsAuditor = require(script.Parent.PhysicsAuditor)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge

local GATE_M = 2.0
local FACE_Z_M = ObstacleTrackBuilder.FACE_Z_M

local ObstacleEdgeManeuvers = {}

local function refPart(car: Model): BasePart
	local body = car:FindFirstChild("Body")
	local weight = if body ~= nil then body:FindFirstChild("#Weight") else nil
	if weight ~= nil and weight:IsA("BasePart") then
		return weight
	end
	return car:FindFirstChild("DriveSeat") :: BasePart
end

local function horizSpeedKmh(part: BasePart): number
	local v = part.AssemblyLinearVelocity
	return Units.msToKmh(Units.studsToMeters(Vector3.new(v.X, 0, v.Z).Magnitude))
end

-- Front wheel centre z (m): the most forward (-Z) front wheel.
local function frontWheelZ(car: Model): number
	local wheels = car:FindFirstChild("Wheels")
	local z = math.huge
	if wheels ~= nil then
		for _, w in wheels:GetChildren() do
			if w:IsA("BasePart") and (w.Name == "FL" or w.Name == "FR" or w.Name == "F") then
				z = math.min(z, Units.studsToMeters(w.Position.Z))
			end
		end
	end
	return z
end

-- Places the car on a lane pad, shifted so its front wheel centres sit `aheadOfFaceM` before the
-- obstacle face, and lets it settle with the parking brake on.
local function placeBeforeFace(
	car: Model,
	bridge: DriverBridge,
	padName: string,
	aheadOfFaceM: number
)
	bridge.setInput(0, 0, 0, true)
	local cf = TestTrackBuilder.computePadCFrame(car, padName, 0)
	if cf == nil then
		return
	end
	car:PivotTo(cf)
	local shiftStuds = Units.metersToStuds(FACE_Z_M + aheadOfFaceM - frontWheelZ(car))
	local target = cf + Vector3.new(0, 0, shiftStuds)
	TestTrackBuilder.placeVehicleOnPad(car, padName, 0)
	car:PivotTo(target)
	bridge.resetVehicle(target)
	task.wait(1.0)
end

function ObstacleEdgeManeuvers.edgeRest(car: Model, bridge: DriverBridge): ScenarioResult
	-- Fixture A in the world: front wheel centres 0.16 m before the 0.20 m step face.
	placeBeforeFace(car, bridge, "EdgeStep20Pad", 0.16)
	bridge.setInput(0, 0, 0, false)
	task.wait(0.3)
	local part = refPart(car)
	local start = part.Position
	local maxDrift, peakKmh = 0, 0
	local t0 = os.clock()
	while os.clock() - t0 < 3.0 do
		RunService.Heartbeat:Wait()
		local d = part.Position - start
		maxDrift = math.max(maxDrift, Units.studsToMeters(Vector3.new(d.X, 0, d.Z).Magnitude))
		peakKmh = math.max(peakKmh, horizSpeedKmh(part))
	end
	bridge.clearInput()
	local passed = maxDrift <= 0.05 and peakKmh <= 0.5
	return {
		name = "ObstacleEdgeRest",
		passed = passed,
		details = string.format("drift=%.3fm peak=%.2fkm/h", maxDrift, peakKmh),
		metrics = { driftMeters = maxDrift, peakKmh = peakKmh },
	}
end

-- Drives toward the face holding `targetKmh` until 1 m before gate G, then coasts. Audits from
-- G for `auditSec` and compares the peak horizontal speed with the speed at G.
local function coastInto(
	car: Model,
	bridge: DriverBridge,
	name: string,
	padName: string,
	targetKmh: number,
	speedTolKmh: number,
	maxHeightGainM: number
): ScenarioResult
	placeBeforeFace(car, bridge, padName, 8.0)
	bridge.setInput(0, 0, 0, false)
	local part = refPart(car)
	local deadline = os.clock() + 10
	while frontWheelZ(car) > FACE_Z_M + GATE_M + 1.0 and os.clock() < deadline do
		local throttle = if horizSpeedKmh(part) < targetKmh then 0.3 else 0
		bridge.setInput(throttle, 0, 0, false)
		RunService.Heartbeat:Wait()
	end
	bridge.setInput(0, 0, 0, false)
	while frontWheelZ(car) > FACE_Z_M + GATE_M and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	local gateKmh = horizSpeedKmh(part)
	local reachedGate = os.clock() < deadline
	local stopAudit = PhysicsAuditor.start(car)
	task.wait(5.0)
	bridge.clearInput()
	local report = stopAudit()
	local passed = reachedGate
		and not report.nanDetected
		and gateKmh >= targetKmh * 0.5
		and report.maxHorizSpeedKmh <= gateKmh + speedTolKmh
		and report.maxHeightGainM <= maxHeightGainM
		and report.minUpY > 0.90
	return {
		name = name,
		passed = passed,
		details = string.format(
			"gate=%.2fkm/h peak=%.2fkm/h maxH=%.2fm minUpY=%.3f reached=%s",
			gateKmh,
			report.maxHorizSpeedKmh,
			report.maxHeightGainM,
			report.minUpY,
			tostring(reachedGate)
		),
		metrics = report,
	}
end

function ObstacleEdgeManeuvers.stepCoastLowSpeed(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleStepCoastLowSpeed", "EdgeStep20Pad", 6, 0.5, 0.85)
end

function ObstacleEdgeManeuvers.tallStepCoast(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleTallStepCoast", "EdgeStep30Pad", 10, 0.5, 0.85)
end

function ObstacleEdgeManeuvers.wallCoast(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "ObstacleWallCoast", "EdgeWallPad", 5, 0.3, 0.10)
end

function ObstacleEdgeManeuvers.flatCoastControl(car: Model, bridge: DriverBridge): ScenarioResult
	return coastInto(car, bridge, "FlatCoastControl", "EdgeFlatPad", 6, 0.5, 0.10)
end

return table.freeze(ObstacleEdgeManeuvers)
