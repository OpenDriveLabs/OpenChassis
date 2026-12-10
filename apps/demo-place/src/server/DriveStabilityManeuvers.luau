--!strict

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local PhysicsAuditor = require(script.Parent.PhysicsAuditor)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge

local DriveStabilityManeuvers = {}

local function makeResult(
	name: string,
	passed: boolean,
	details: string,
	metrics: any
): ScenarioResult
	return { name = name, passed = passed, details = details, metrics = metrics }
end

local function placeAndSettle(car: Model, bridge: DriverBridge, padName: string, extraM: number)
	bridge.setInput(0, 0, 0, true)
	local cf = TestTrackBuilder.computePadCFrame(car, padName, extraM)
	if cf ~= nil then
		TestTrackBuilder.placeVehicleOnPad(car, padName, extraM)
		bridge.resetVehicle(cf)
	end
	task.wait(0.5)
	bridge.setInput(0, 0, 0, false)
	task.wait(0.1)
end

function DriveStabilityManeuvers.seatEntryStability(
	car: Model,
	bridge: DriverBridge
): ScenarioResult
	placeAndSettle(car, bridge, "DefaultPad", 0)
	bridge.unseat()
	task.wait(0.6)

	local body = car:FindFirstChild("Body")
	local hull = if body ~= nil then body:FindFirstChild("#CollisionHull") else nil
	local hullGroupOk = hull ~= nil
		and hull:IsA("BasePart")
		and hull.CollisionGroup == "OpenChassisHull"
		and not PhysicsService:CollisionGroupsAreCollidable(
			"OpenChassisHull",
			"OpenChassisCharacter"
		)

	local stopAudit = PhysicsAuditor.start(car)
	bridge.startWheelAudit()
	local seated = bridge.sit()
	task.wait(0.6)
	bridge.unseat()
	task.wait(0.6)
	local reSeated = bridge.sit()
	task.wait(0.6)
	local wheelAudit = bridge.stopWheelAudit()
	local report = stopAudit()
	report.maxWheelJitterMm = wheelAudit.maxWheelJitterMm
	report.maxGroundPenetrationM = wheelAudit.maxGroundPenetrationM

	local passed = seated
		and reSeated
		and hullGroupOk
		and not report.nanDetected
		and report.maxMoveMeters <= 0.15
		and report.maxSpeedKmh <= 2.0
		and report.maxHeightGainM <= 0.10
		and report.minUpY > 0.98

	return makeResult(
		"SeatEntryStability",
		passed,
		string.format(
			"seated=%s/%s hullGrp=%s move=%.3fm peak=%.2fkm/h maxH=%.3fm jitter=%.2fmm",
			tostring(seated),
			tostring(reSeated),
			tostring(hullGroupOk),
			report.maxMoveMeters,
			report.maxSpeedKmh,
			report.maxHeightGainM,
			report.maxWheelJitterMm
		),
		report
	)
end

function DriveStabilityManeuvers.wheelJitterCheck(car: Model, bridge: DriverBridge): ScenarioResult
	placeAndSettle(car, bridge, "DefaultPad", 0)
	local stopRest = PhysicsAuditor.start(car)
	bridge.startWheelAudit()
	task.wait(1.5)
	local restWheel = bridge.stopWheelAudit()
	local restReport = stopRest()
	restReport.maxWheelJitterMm = restWheel.maxWheelJitterMm

	placeAndSettle(car, bridge, "StraightPad", 0)
	local stopCruise = PhysicsAuditor.start(car)
	bridge.startWheelAudit()
	bridge.setInput(0.35, 0, 0, false)
	task.wait(1.5)
	bridge.clearInput()
	local cruiseWheel = bridge.stopWheelAudit()
	local cruiseReport = stopCruise()
	cruiseReport.maxWheelJitterMm = cruiseWheel.maxWheelJitterMm

	local passed = not restReport.nanDetected
		and not cruiseReport.nanDetected
		and restWheel.samples > 20
		and cruiseWheel.samples > 20
		and restReport.maxWheelJitterMm <= 2.5
		and cruiseReport.maxWheelJitterMm <= 5.0

	return makeResult(
		"WheelJitterCheck",
		passed,
		string.format(
			"restJitter=%.2fmm cruiseJitter=%.2fmm clientSamples=%d/%d clientHeartbeats=%d/%d",
			restReport.maxWheelJitterMm,
			cruiseReport.maxWheelJitterMm,
			restWheel.samples,
			cruiseWheel.samples,
			restWheel.heartbeats or -1,
			cruiseWheel.heartbeats or -1
		),
		{ rest = restReport, cruise = cruiseReport }
	)
end

function DriveStabilityManeuvers.highDropNoPenetration(
	car: Model,
	bridge: DriverBridge
): ScenarioResult
	bridge.setInput(0, 0, 0, true)
	local cf = TestTrackBuilder.computePadCFrame(car, "DropPad", 4.0)
	if cf ~= nil then
		TestTrackBuilder.placeVehicleOnPad(car, "DropPad", 4.0)
		bridge.resetVehicle(cf)
	end

	local stopAudit = PhysicsAuditor.start(car)
	bridge.startWheelAudit()
	task.wait(2.2)
	bridge.clearInput()
	local wheelAudit = bridge.stopWheelAudit()
	local report = stopAudit()
	report.maxWheelJitterMm = wheelAudit.maxWheelJitterMm
	report.maxGroundPenetrationM = wheelAudit.maxGroundPenetrationM

	local passed = not report.nanDetected
		and report.maxGroundPenetrationM <= 0.14
		and report.minUpY > 0.92
		and report.finalVerticalVelMs < 0.6

	return makeResult(
		"HighDropNoPenetration",
		passed,
		string.format(
			"maxPen=%.3fm minUpY=%.3f finalVz=%.3fm/s jitter=%.2fmm",
			report.maxGroundPenetrationM,
			report.minUpY,
			report.finalVerticalVelMs,
			report.maxWheelJitterMm
		),
		report
	)
end

function DriveStabilityManeuvers.highSpeedWallImpact(
	car: Model,
	bridge: DriverBridge
): ScenarioResult
	placeAndSettle(car, bridge, "WallImpactPad", 0)
	local stopAudit = PhysicsAuditor.start(car)
	bridge.setInput(1, 0, 0, false)
	task.wait(4.0)
	bridge.clearInput()
	local report = stopAudit()

	-- Wall front face is at z = -139.0 m, back face at -141.0 m; car starts at z = -105 m.
	local passed = not report.nanDetected
		and report.maxSpeedKmh > 60
		and report.minZMeters <= -135.0
		and report.minZMeters >= -141.5
		and report.minUpY > 0.50

	return makeResult(
		"HighSpeedWallImpact",
		passed,
		string.format(
			"peak=%.1fkm/h minZ=%.2fm finalZ=%.2fm minUpY=%.3f",
			report.maxSpeedKmh,
			report.minZMeters,
			report.finalZMeters,
			report.minUpY
		),
		report
	)
end

function DriveStabilityManeuvers.obstacleCurbCheck(car: Model, bridge: DriverBridge): ScenarioResult
	placeAndSettle(car, bridge, "BumpPad", 0)
	local stopAudit = PhysicsAuditor.start(car)
	bridge.startWheelAudit()
	bridge.setInput(0.75, 0, 0, false)
	task.wait(4.0)
	bridge.clearInput()
	local wheelAudit = bridge.stopWheelAudit()
	local report = stopAudit()
	report.maxWheelJitterMm = wheelAudit.maxWheelJitterMm
	report.maxGroundPenetrationM = wheelAudit.maxGroundPenetrationM

	local passed = not report.nanDetected
		and report.maxMoveMeters > 15
		and report.maxGroundPenetrationM <= 0.18
		and report.maxHeightGainM <= 0.85
		and report.maxVerticalVelMs <= 4.5
		and report.minUpY > 0.90

	return makeResult(
		"ObstacleCurbCheck",
		passed,
		string.format(
			"dist=%.1fm maxPen=%.3fm maxH=%.2fm maxVy=%.2fm/s minUpY=%.3f jitter=%.2fmm",
			report.maxMoveMeters,
			report.maxGroundPenetrationM,
			report.maxHeightGainM,
			report.maxVerticalVelMs,
			report.minUpY,
			report.maxWheelJitterMm
		),
		report
	)
end

function DriveStabilityManeuvers.obstacleCoastNoBoost(
	car: Model,
	bridge: DriverBridge
): ScenarioResult
	placeAndSettle(car, bridge, "BumpPad", 0)
	bridge.setInput(0.75, 0, 0, false)
	task.wait(2.0)
	bridge.setInput(0, 0, 0, false)
	task.wait(0.35)

	local body = car:FindFirstChild("Body")
	local weightInst = if body ~= nil then body:FindFirstChild("#Weight") else nil
	local refPart = if weightInst ~= nil and weightInst:IsA("BasePart")
		then weightInst
		else car:FindFirstChild("DriveSeat") :: BasePart
	local vel = refPart.AssemblyLinearVelocity
	local entrySpeedKmh = Units.msToKmh(Units.studsToMeters(Vector3.new(vel.X, 0, vel.Z).Magnitude))

	local stopAudit = PhysicsAuditor.start(car)
	task.wait(2.5)
	bridge.clearInput()
	local report = stopAudit()

	local speedGainKmh = report.maxHorizSpeedKmh - entrySpeedKmh
	local passed = not report.nanDetected
		and entrySpeedKmh > 18
		and report.maxMoveMeters > 10
		and speedGainKmh <= 1.5
		and report.maxHeightGainM <= 0.85
		and report.maxVerticalVelMs <= 4.5
		and report.minUpY > 0.90

	return makeResult(
		"ObstacleCoastNoBoost",
		passed,
		string.format(
			"entry=%.1fkm/h peakHoriz=%.1fkm/h gain=%.2fkm/h maxH=%.2fm maxVy=%.2fm/s dist=%.1fm minUpY=%.3f",
			entrySpeedKmh,
			report.maxHorizSpeedKmh,
			speedGainKmh,
			report.maxHeightGainM,
			report.maxVerticalVelMs,
			report.maxMoveMeters,
			report.minUpY
		),
		report
	)
end

return table.freeze(DriveStabilityManeuvers)
