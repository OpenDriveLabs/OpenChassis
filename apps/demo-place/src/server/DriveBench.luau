--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local Profiler = OpenChassisCore.Profiler
local Version = OpenChassisCore.Version

export type ScenarioResult = {
	name: string,
	passed: boolean,
	details: string,
}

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
			"Verified %d SpawnPads and %d MaterialStrips",
			#EXPECTED_PADS,
			#strips:GetChildren()
		),
	}
end

local function runBaselineCarHealth(): ScenarioResult
	local vehicles = Workspace:FindFirstChild("Vehicles")
	if vehicles == nil then
		return fail("BaselineCarHealth", "Missing Workspace.Vehicles")
	end

	local car = vehicles:FindFirstChild("DemoCar")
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
		return { name = "Phase1CleanCarCheck", passed = false, details = "Core.Server not running" }
	end

	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if car == nil or not car:IsA("Model") then
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = "Missing Workspace.Vehicles.DemoCar",
		}
	end

	if not CollectionService:HasTag(car, "Vehicle") then
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = "DemoCar missing 'Vehicle' tag",
		}
	end

	if car:GetAttribute("TuneId") ~= "Default" then
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = "DemoCar missing TuneId='Default'",
		}
	end

	if not OpenChassisCore.VehicleRig.hasZeroScripts(car) then
		return { name = "Phase1CleanCarCheck", passed = false, details = "DemoCar contains scripts" }
	end

	local registry = OpenChassisCore.Server.getRegistry()
	if registry == nil or registry.get(car) == nil then
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = "DemoCar not registered in VehicleRegistry",
		}
	end

	if car:GetAttribute("OpenChassisInitialized") ~= true then
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = "DemoCar not initialized by ChassisInitializer",
		}
	end

	local body = car:FindFirstChild("Body")
	local weight = if body ~= nil then body:FindFirstChild("#Weight") else nil
	if weight == nil then
		return { name = "Phase1CleanCarCheck", passed = false, details = "Missing Body.#Weight" }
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
		return {
			name = "Phase1CleanCarCheck",
			passed = false,
			details = string.format(
				"Expected 4 initialized wheels with #AV/#BV, found %d",
				wheelCount
			),
		}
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

local SCENARIO_RUNNERS: { [string]: () -> ScenarioResult } = {
	BaselineTrackCheck = runBaselineTrackCheck,
	BaselineCarHealth = runBaselineCarHealth,
	Phase1CleanCarCheck = runPhase1CleanCarCheck,
	ProfilerSanity = runProfilerSanity,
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

	local results: { ScenarioResult } = {}
	local allPassed = true

	for _, name in requested do
		local runner = SCENARIO_RUNNERS[name]
		local res: ScenarioResult
		if runner == nil then
			res = { name = name, passed = false, details = "Unknown scenario: " .. name }
		else
			res = runner()
		end
		if not res.passed then
			allPassed = false
		end
		table.insert(results, res)
	end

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
