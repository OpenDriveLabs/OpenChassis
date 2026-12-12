--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

local ContactEdgeProbe = require(script.Parent.ContactEdgeProbe)
local DriveManeuvers = require(script.Parent.DriveManeuvers)
local DriveStabilityManeuvers = require(script.Parent.DriveStabilityManeuvers)
local DriveStaticChecks = require(script.Parent.DriveStaticChecks)
local FrameRateProbe = require(script.Parent.FrameRateProbe)
local ObstacleEdgeManeuvers = require(script.Parent.ObstacleEdgeManeuvers)
local ObstacleMultiFps = require(script.Parent.ObstacleMultiFps)

local Profiler = OpenChassisCore.Profiler
local Version = OpenChassisCore.Version

export type ScenarioResult = DriveManeuvers.ManeuverResult

local DriveBench = {}

local MANEUVER_RUNNERS: { [string]: (Model, DriveManeuvers.DriverBridge) -> ScenarioResult } = {
	RestStability = DriveManeuvers.restStability,
	StraightAcceleration = DriveManeuvers.straightAcceleration,
	StepSteerLeftRight = DriveManeuvers.stepSteerLeftRight,
	BrakeAndReverse = DriveManeuvers.brakeAndReverse,
	BrakeAndSteer = DriveManeuvers.brakeAndSteer,
	SuspensionDrop = DriveManeuvers.suspensionDrop,
	SuspensionBumps = DriveManeuvers.suspensionBumps,
	SuspensionSlope = DriveManeuvers.suspensionSlope,
	SurfaceGripComparison = DriveManeuvers.surfaceGripComparison,
	SeatEntryStability = DriveStabilityManeuvers.seatEntryStability,
	WheelJitterCheck = DriveStabilityManeuvers.wheelJitterCheck,
	HighDropNoPenetration = DriveStabilityManeuvers.highDropNoPenetration,
	HighSpeedWallImpact = DriveStabilityManeuvers.highSpeedWallImpact,
	ObstacleCurbCheck = DriveStabilityManeuvers.obstacleCurbCheck,
	ObstacleCoastNoBoost = DriveStabilityManeuvers.obstacleCoastNoBoost,
	FlatCoastControl = ObstacleEdgeManeuvers.flatCoastControl,
	ObstacleEdgeRest = ObstacleEdgeManeuvers.edgeRest,
	ObstacleStepCoastLowSpeed = ObstacleEdgeManeuvers.stepCoastLowSpeed,
	ObstacleTallStepCoast = ObstacleEdgeManeuvers.tallStepCoast,
	ObstacleWallCoast = ObstacleEdgeManeuvers.wallCoast,
	-- Diagnostic only, not in the default run (wheel-contact-edge-force.md §5.4).
	ClientFrameRateProbe = FrameRateProbe.run,
	-- Opt-in: needs a host above 120 Hz (wheel-contact-edge-force.md §5.4, Amendment 2).
	ObstacleStepCoastMultiFps = ObstacleMultiFps.run,
}

function DriveBench.tryRun()
	local rawArgs = StudioTestService:GetTestArgs()
	if typeof(rawArgs) ~= "table" then
		return
	end
	local args = rawArgs :: { [string]: any }
	if args.bench ~= "DriveBench" then
		return
	end

	local requested: { string } = if typeof(args.scenarios) == "table"
		then args.scenarios :: { string }
		else {
			"BaselineTrackCheck",
			"BaselineCarHealth",
			"Phase1CleanCarCheck",
			"ProfilerSanity",
		}

	local needsDriver = false
	for _, name in requested do
		if MANEUVER_RUNNERS[name] ~= nil then
			needsDriver = true
			break
		end
	end

	local bridge: DriveManeuvers.DriverBridge? = nil
	local cleanupBridge: () -> () = function() end
	local bridgeErr: string? = nil
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if needsDriver then
		if car ~= nil and car:IsA("Model") then
			bridge, cleanupBridge, bridgeErr = DriveManeuvers.setupVirtualDriver(car)
		else
			bridgeErr = "Missing Workspace.Vehicles.DemoCar"
		end
	end

	local results: { ScenarioResult } = {}
	local allPassed = true
	for _, name in requested do
		local staticRunner: (() -> ScenarioResult)? = if name == "ContactEdgeProbe"
			then ContactEdgeProbe.ContactEdgeProbe
			else (DriveStaticChecks :: { [string]: () -> ScenarioResult })[name]
		local maneuverRunner = MANEUVER_RUNNERS[name]
		local res: ScenarioResult
		if staticRunner ~= nil then
			res = staticRunner()
		elseif maneuverRunner ~= nil then
			if bridge ~= nil and car ~= nil and car:IsA("Model") then
				res = maneuverRunner(car, bridge)
			else
				res = {
					name = name,
					passed = false,
					details = tostring(bridgeErr or "VirtualDriver unavailable"),
				}
			end
		else
			res = { name = name, passed = false, details = "Unknown scenario: " .. name }
		end
		if not res.passed then
			allPassed = false
		end
		table.insert(results, res)
	end

	cleanupBridge()
	local summaries = Profiler.summarizeAll()
	local budgetCheck = Profiler.checkBudgets(summaries)
	if not budgetCheck.passed then
		allPassed = false
	end

	StudioTestService:EndTest({
		passed = allPassed,
		version = Version.STRING,
		scenarios = results,
		profiler = summaries,
		engineStats = Profiler.sampleEngineStats(),
		violations = budgetCheck.violations,
	})
end

return table.freeze(DriveBench)
