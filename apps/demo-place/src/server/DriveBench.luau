--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveManeuvers = require(script.Parent.DriveManeuvers)

local Profiler = OpenChassisCore.Profiler
local Version = OpenChassisCore.Version

export type ScenarioResult = DriveManeuvers.ManeuverResult

local DriveBench = {}

local EXPECTED_PADS = {
	"DefaultPad",
	"DropPad",
	"Slope15Pad",
	"StraightPad",
	"BumpPad",
	"SkidpadPad",
}

local function fail(name: string, details: string): ScenarioResult
	return { name = name, passed = false, details = details }
end

local function runBaselineTrackCheck(): ScenarioResult
	local track = Workspace:FindFirstChild("TestTrack")
	if track == nil or not track:IsA("Folder") then
		return fail("BaselineTrackCheck", "Missing Workspace.TestTrack")
	end
	if Workspace:FindFirstChild("Baseplate") ~= nil then
		return fail("BaselineTrackCheck", "Default Baseplate conflicts with TestTrack")
	end
	if track:FindFirstChild("InfiniteGround") == nil then
		return fail("BaselineTrackCheck", "Missing InfiniteGround folder")
	end
	if
		track:FindFirstChild("MainStraight_0_500m") == nil
		or track:FindFirstChild("MainStraight_500_1000m") == nil
	then
		return fail("BaselineTrackCheck", "Missing segmented MainStraight parts")
	end

	local pads = track:FindFirstChild("SpawnPads")
	if pads == nil then
		return fail("BaselineTrackCheck", "Missing SpawnPads folder")
	end
	for _, padName in EXPECTED_PADS do
		if pads:FindFirstChild(padName) == nil then
			return fail("BaselineTrackCheck", "Missing spawn pad: " .. padName)
		end
	end

	local strips = track:FindFirstChild("MaterialStrips")
	if strips == nil or #strips:GetChildren() < 6 then
		return fail("BaselineTrackCheck", "Missing MaterialStrips")
	end
	for _, strip in strips:GetChildren() do
		if strip:GetAttribute("Wetness") == nil then
			return fail("BaselineTrackCheck", "Missing Wetness attribute on " .. strip.Name)
		end
	end

	return {
		name = "BaselineTrackCheck",
		passed = true,
		details = string.format(
			"Verified InfiniteGround, segmented straight, %d SpawnPads, %d MaterialStrips",
			#EXPECTED_PADS,
			#strips:GetChildren()
		),
	}
end

local function runBaselineCarHealth(): ScenarioResult
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if car == nil or not car:IsA("Model") then
		return fail("BaselineCarHealth", "Missing DemoCar Model")
	end
	local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
	if seat == nil then
		return fail("BaselineCarHealth", "Missing VehicleSeat in DemoCar")
	end
	return {
		name = "BaselineCarHealth",
		passed = true,
		details = string.format("DemoCar ready with seat %s", seat.Name),
	}
end

local function runPhase1CleanCarCheck(): ScenarioResult
	if not OpenChassisCore.Server.isRunning() then
		return fail("Phase1CleanCarCheck", "Core.Server not running")
	end
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if car == nil or not car:IsA("Model") then
		return fail("Phase1CleanCarCheck", "Missing Workspace.Vehicles.DemoCar")
	end
	if not CollectionService:HasTag(car, "Vehicle") then
		return fail("Phase1CleanCarCheck", "DemoCar missing 'Vehicle' tag")
	end
	if car:GetAttribute("TuneId") ~= "Default" then
		return fail("Phase1CleanCarCheck", "DemoCar missing TuneId='Default'")
	end
	if not OpenChassisCore.VehicleRig.hasZeroScripts(car) then
		return fail("Phase1CleanCarCheck", "DemoCar contains scripts")
	end
	local registry = OpenChassisCore.Server.getRegistry()
	if registry == nil or registry.get(car) == nil then
		return fail("Phase1CleanCarCheck", "DemoCar not registered in VehicleRegistry")
	end
	if car:GetAttribute("OpenChassisInitialized") ~= true then
		return fail("Phase1CleanCarCheck", "DemoCar not initialized by ChassisInitializer")
	end
	local body = car:FindFirstChild("Body")
	if body == nil or body:FindFirstChild("#Weight") == nil then
		return fail("Phase1CleanCarCheck", "Missing Body.#Weight")
	end

	local wheelsFolder = car:FindFirstChild("Wheels")
	local wheelCount = 0
	if wheelsFolder ~= nil then
		for _, w in wheelsFolder:GetChildren() do
			if
				w:IsA("BasePart")
				and w:FindFirstChild("#AV") ~= nil
				and w:FindFirstChild("#BV") ~= nil
			then
				wheelCount += 1
			end
		end
	end
	if wheelCount < 4 then
		return fail("Phase1CleanCarCheck", string.format("Expected 4 wheels, found %d", wheelCount))
	end
	return {
		name = "Phase1CleanCarCheck",
		passed = true,
		details = string.format(
			"Zero-script DemoCar registered & initialized (%d wheels)",
			wheelCount
		),
	}
end

local function runProfilerSanity(): ScenarioResult
	Profiler.reset()
	Profiler.setMicroProfilerEnabled(true)
	Profiler.setEnabled(true)

	local sink = 0
	for i = 1, 200 do
		Profiler.beginScope("LocalVehicleStep")
		local vMs = Units.kmhToMs(60 + (i % 40))
		sink += Units.metersToStuds(vMs * (1 / 60))
		Profiler.endScope("LocalVehicleStep")
	end

	Profiler.setEnabled(false)
	Profiler.setMicroProfilerEnabled(false)

	local summaries = Profiler.summarizeAll()
	local budgetResult = Profiler.checkBudgets(summaries)
	local localSummary = summaries["LocalVehicleStep"]
	local passed = budgetResult.passed
		and localSummary ~= nil
		and localSummary.count == 200
		and sink > 0
	return {
		name = "ProfilerSanity",
		passed = passed,
		details = if passed
			then string.format(
				"200 samples p50=%.4fms p95=%.4fms p99=%.4fms",
				localSummary.p50Ms,
				localSummary.p95Ms,
				localSummary.p99Ms
			)
			else table.concat(budgetResult.violations, "; "),
	}
end

local STATIC_RUNNERS: { [string]: () -> ScenarioResult } = {
	BaselineTrackCheck = runBaselineTrackCheck,
	BaselineCarHealth = runBaselineCarHealth,
	Phase1CleanCarCheck = runPhase1CleanCarCheck,
	ProfilerSanity = runProfilerSanity,
}

local MANEUVER_RUNNERS: { [string]: (Model, DriveManeuvers.DriverBridge) -> ScenarioResult } = {
	RestStability = DriveManeuvers.restStability,
	StraightAcceleration = DriveManeuvers.straightAcceleration,
	StepSteerLeftRight = DriveManeuvers.stepSteerLeftRight,
	BrakeAndReverse = DriveManeuvers.brakeAndReverse,
	SuspensionDrop = DriveManeuvers.suspensionDrop,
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
		local staticRunner = STATIC_RUNNERS[name]
		local maneuverRunner = MANEUVER_RUNNERS[name]
		local res: ScenarioResult
		if staticRunner ~= nil then
			res = staticRunner()
		elseif maneuverRunner ~= nil then
			if bridge ~= nil and car ~= nil and car:IsA("Model") then
				res = maneuverRunner(car, bridge)
			else
				res = fail(name, tostring(bridgeErr or "VirtualDriver unavailable"))
			end
		else
			res = fail(name, "Unknown scenario: " .. name)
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
