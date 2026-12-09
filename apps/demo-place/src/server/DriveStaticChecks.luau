--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Units = Physics.Units

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local DrivePhaseChecks = require(script.Parent.DrivePhaseChecks)

local Profiler = OpenChassisCore.Profiler

type ScenarioResult = DriveManeuvers.ManeuverResult

local EXPECTED_PADS = {
	"DefaultPad",
	"DropPad",
	"Slope15Pad",
	"StraightPad",
	"BumpPad",
	"SkidpadPad",
	"DryStripPad",
	"IceStripPad",
	"WallImpactPad",
}

local function fail(name: string, details: string): ScenarioResult
	return { name = name, passed = false, details = details }
end

local function pass(name: string, details: string): ScenarioResult
	return { name = name, passed = true, details = details }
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

	return pass(
		"BaselineTrackCheck",
		string.format(
			"Verified InfiniteGround, segmented straight, %d SpawnPads, %d MaterialStrips",
			#EXPECTED_PADS,
			#strips:GetChildren()
		)
	)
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
	return pass("BaselineCarHealth", string.format("DemoCar ready with seat %s", seat.Name))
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
			if w:IsA("BasePart") then
				wheelCount += 1
			end
		end
	end
	if wheelCount < 4 then
		return fail("Phase1CleanCarCheck", string.format("Expected 4 wheels, found %d", wheelCount))
	end
	return pass(
		"Phase1CleanCarCheck",
		string.format("Zero-script DemoCar registered & initialized (%d wheels)", wheelCount)
	)
end

local function runPhase2ShapecastCheck(): ScenarioResult
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	if car == nil or not car:IsA("Model") then
		return fail("Phase2ShapecastCheck", "Missing Workspace.Vehicles.DemoCar")
	end
	for _, desc in car:GetDescendants() do
		if desc:IsA("SpringConstraint") then
			return fail(
				"Phase2ShapecastCheck",
				"Found legacy SpringConstraint: " .. desc:GetFullName()
			)
		end
	end
	local wheelsFolder = car:FindFirstChild("Wheels")
	if wheelsFolder == nil then
		return fail("Phase2ShapecastCheck", "Missing Wheels folder")
	end
	local motorCount = 0
	for _, w in wheelsFolder:GetChildren() do
		if w:IsA("BasePart") then
			if w.CanCollide or not w.Massless then
				return fail(
					"Phase2ShapecastCheck",
					"Wheel must be non-collidable & Massless: " .. w.Name
				)
			end
			local motor = w:FindFirstChild("WheelVisualMotor")
			if motor == nil or not motor:IsA("Motor6D") then
				return fail("Phase2ShapecastCheck", "Missing WheelVisualMotor on " .. w.Name)
			end
			motorCount += 1
		end
	end
	if motorCount < 4 then
		return fail(
			"Phase2ShapecastCheck",
			string.format("Expected 4 motors, found %d", motorCount)
		)
	end
	return pass(
		"Phase2ShapecastCheck",
		string.format("Zero SpringConstraints; %d Motor6D visual wheels verified", motorCount)
	)
end

local function runPhase3TirePowertrainCheck(): ScenarioResult
	local defaultTune = OpenChassisCore.Tunes.get("Default")
	if defaultTune == nil then
		return fail("Phase3TirePowertrainCheck", "Missing Default tune")
	end
	if
		defaultTune.BasicTire.gripMu <= 0
		or defaultTune.BasicSteering.maxSteerDeg <= 0
		or defaultTune.BasicPowertrain.peakTorqueNm <= 0
		or #defaultTune.BasicPowertrain.gearRatios < 1
	then
		return fail("Phase3TirePowertrainCheck", "Invalid BasicTire/Steering/Powertrain tune")
	end
	local peakTorque = Physics.Powertrain.evaluateTorqueNm(
		defaultTune.BasicPowertrain,
		defaultTune.BasicPowertrain.peakTorqueRpm
	)
	if peakTorque <= 0 then
		return fail("Phase3TirePowertrainCheck", "Powertrain.evaluateTorqueNm <= 0")
	end

	local clientFolder = ReplicatedStorage.OpenChassis.Core:FindFirstChild("Client")
	if clientFolder == nil then
		return fail("Phase3TirePowertrainCheck", "Missing Core.Client folder")
	end
	if clientFolder:FindFirstChild("VehicleDriveController") == nil then
		return fail("Phase3TirePowertrainCheck", "Missing VehicleDriveController")
	end
	local legacyNames = {
		"ContactTractionController",
		"EngineController",
		"ClutchController",
		"TransmissionController",
		"SteeringController",
	}
	for _, legacyName in legacyNames do
		if clientFolder:FindFirstChild(legacyName) ~= nil then
			return fail(
				"Phase3TirePowertrainCheck",
				"Legacy controller still present: " .. legacyName
			)
		end
	end

	return pass(
		"Phase3TirePowertrainCheck",
		string.format(
			"SI Tire/Steering/Powertrain active (peak=%.0f N*m, %d gears); legacy controllers removed",
			peakTorque,
			#defaultTune.BasicPowertrain.gearRatios
		)
	)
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

return table.freeze({
	BaselineTrackCheck = runBaselineTrackCheck,
	BaselineCarHealth = runBaselineCarHealth,
	Phase1CleanCarCheck = runPhase1CleanCarCheck,
	Phase2ShapecastCheck = runPhase2ShapecastCheck,
	Phase3TirePowertrainCheck = runPhase3TirePowertrainCheck,
	Phase4SimcadeCheck = DrivePhaseChecks.Phase4SimcadeCheck,
	Phase5MultiplayerCheck = DrivePhaseChecks.Phase5MultiplayerCheck,
	Phase6SdkCheck = DrivePhaseChecks.Phase6SdkCheck,
	ProfilerSanity = runProfilerSanity,
})
