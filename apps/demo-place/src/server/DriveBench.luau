--!strict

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

local function runBaselineTrackCheck(): ScenarioResult
	local track = Workspace:FindFirstChild("TestTrack")
	if track == nil or not track:IsA("Folder") then
		return {
			name = "BaselineTrackCheck",
			passed = false,
			details = "Missing Workspace.TestTrack",
		}
	end

	local pads = track:FindFirstChild("SpawnPads")
	if pads == nil then
		return { name = "BaselineTrackCheck", passed = false, details = "Missing SpawnPads folder" }
	end

	for _, padName in EXPECTED_PADS do
		if pads:FindFirstChild(padName) == nil then
			return {
				name = "BaselineTrackCheck",
				passed = false,
				details = "Missing spawn pad: " .. padName,
			}
		end
	end

	local strips = track:FindFirstChild("MaterialStrips")
	if strips == nil or #strips:GetChildren() < 6 then
		return { name = "BaselineTrackCheck", passed = false, details = "Missing MaterialStrips" }
	end

	for _, strip in strips:GetChildren() do
		if strip:GetAttribute("Wetness") == nil then
			return {
				name = "BaselineTrackCheck",
				passed = false,
				details = "Missing Wetness attribute on " .. strip.Name,
			}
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
		return { name = "BaselineCarHealth", passed = false, details = "Missing Workspace.Vehicles" }
	end

	local car = vehicles:FindFirstChild("A-Chassis-1.7.2")
	if car == nil or not car:IsA("Model") then
		return {
			name = "BaselineCarHealth",
			passed = false,
			details = "Missing A-Chassis-1.7.2 Model",
		}
	end

	local seat = car:FindFirstChildWhichIsA("VehicleSeat", true)
	if seat == nil then
		return {
			name = "BaselineCarHealth",
			passed = false,
			details = "Missing VehicleSeat in A-Chassis-1.7.2",
		}
	end

	return {
		name = "BaselineCarHealth",
		passed = true,
		details = string.format("Baseline vehicle ready with seat %s", seat.Name),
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
		else { "BaselineTrackCheck", "BaselineCarHealth", "ProfilerSanity" }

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
