--!strict

local AeroBallastTests = require("./AeroBallastTests")
local BugHunterTests = require("./BugHunterTests")
local DashboardFormatTests = require("./DashboardFormatTests")
local DrivetrainBrakesTests = require("./DrivetrainBrakesTests")
local FrameRateVerdictTests = require("./FrameRateVerdictTests")
local Harness = require("./Harness")
local IgnitionPluginTests = require("./IgnitionPluginTests")
local KinematicsDeformTests = require("./KinematicsDeformTests")
local MagicFormula61Tests = require("./MagicFormula61Tests")
local MultiFpsVerdictTests = require("./MultiFpsVerdictTests")
local MultiplayerSoakTests = require("./MultiplayerSoakTests")
local MultiplayerTests = require("./MultiplayerTests")
local NextGenRuntimeTests = require("./NextGenRuntimeTests")
local Physics = require("../src")
local PropertyTests = require("./PropertyTests")
local SdkTests = require("./SdkTests")
local SimcadePhysicsTests = require("./SimcadePhysicsTests")
local StarterPluginTests = require("./StarterPluginTests")
local StepTraversalTests = require("./StepTraversalTests")
local SuspensionTests = require("./SuspensionTests")
local TireEnvThermalTests = require("./TireEnvThermalTests")
local TireFeedbackTests = require("./TireFeedbackTests")
local TirePowertrainTests = require("./TirePowertrainTests")
local TireRateTests = require("./TireRateTests")
local Units = require("../src/Units")
local VehicleTests = require("./sim/VehicleTests")
local Version = require("../../core/src/Shared/Version")
local VersionTests = require("./VersionTests")
local WheelContactTests = require("./WheelContactTests")

local EPSILON = 1e-6

Harness.test("Units: meters <-> studs round-trip", function()
	local meters = 2.5
	local studs = Units.metersToStuds(meters)
	Harness.assertNear(studs, 2.5 / 0.28, EPSILON, "metersToStuds")
	Harness.assertNear(Units.studsToMeters(studs), meters, EPSILON, "studsToMeters")
end)

Harness.test("Units: km/h <-> m/s round-trip", function()
	local kmh = 108
	local ms = Units.kmhToMs(kmh)
	Harness.assertNear(ms, 30, EPSILON, "kmhToMs")
	Harness.assertNear(Units.msToKmh(ms), kmh, EPSILON, "msToKmh")
end)

Harness.test("Units: RPM <-> rad/s round-trip", function()
	local rpm = 6000
	local radPerSec = Units.rpmToRadPerSec(rpm)
	Harness.assertNear(radPerSec, 200 * math.pi, EPSILON, "rpmToRadPerSec")
	Harness.assertNear(Units.radPerSecToRpm(radPerSec), rpm, EPSILON, "radPerSecToRpm")
end)

Harness.test("Units: kg <-> RMU and Roblox force/torque/spring conversions", function()
	local kg = 1440
	local rmu = Units.kgToRmu(kg)
	Harness.assertNear(rmu, kg / 21.952, EPSILON, "kgToRmu")
	Harness.assertNear(Units.rmuToKg(rmu), kg, EPSILON, "rmuToKg")

	local expectedForce = 100 * (1 / 21.952) * (1 / 0.28)
	Harness.assertNear(
		Units.newtonsToRobloxForce(100),
		expectedForce,
		EPSILON,
		"newtonsToRobloxForce"
	)
	Harness.assertNear(
		Units.nmToRobloxTorque(100),
		expectedForce * (1 / 0.28),
		EPSILON,
		"nmToRobloxTorque"
	)
	Harness.assertNear(
		Units.kgfMmToRobloxStiffness(10),
		10 * 9806.65 / 21.952,
		EPSILON,
		"kgfMmToRobloxStiffness"
	)
	Harness.assertNear(
		Units.thousandsKgSToRobloxDamping(3.9),
		3900 / 21.952,
		EPSILON,
		"thousandsKgSToRobloxDamping"
	)
end)

Harness.test("Units: deterministic fuzz round-trip (1,000 samples, zero NaN/Inf)", function()
	local rng = Harness.createRng(20261208)
	for i = 1, 1000 do
		local meters = rng:nextRange(-5000, 5000)
		local kmh = rng:nextRange(-400, 400)
		local rpm = rng:nextRange(-15000, 15000)

		local backMeters = Units.studsToMeters(Units.metersToStuds(meters))
		local backKmh = Units.msToKmh(Units.kmhToMs(kmh))
		local backRpm = Units.radPerSecToRpm(Units.rpmToRadPerSec(rpm))

		Harness.assertNear(backMeters, meters, 1e-9, string.format("fuzz meters #%d", i))
		Harness.assertNear(backKmh, kmh, 1e-9, string.format("fuzz kmh #%d", i))
		Harness.assertNear(backRpm, rpm, 1e-8, string.format("fuzz rpm #%d", i))
	end
end)

Harness.test("Version: SemVer parse, compare, and minCoreVersion checks", function()
	local current = Version.parse(Version.STRING)
	local prev = Version.parse("0.9.0")
	local nextMajor = Version.parse("2.0.0")
	Harness.assertTrue(current ~= nil, "current Version.STRING parses")
	Harness.assertTrue(prev ~= nil and nextMajor ~= nil, "reference versions parse")
	if current ~= nil and prev ~= nil and nextMajor ~= nil then
		Harness.assertEqual(Version.compare(current, prev), 1, "current > 0.9.0")
		Harness.assertEqual(Version.compare(current, nextMajor), -1, "current < 2.0.0")
	end
	Harness.assertTrue(Version.satisfiesMinVersion("0.7.0"), "satisfies 0.7.0")
	Harness.assertTrue(Version.satisfiesMinVersion("0.9.0"), "satisfies 0.9.0")
	Harness.assertTrue(Version.satisfiesMinVersion("1.0.0"), "satisfies 1.0.0")
	Harness.assertTrue(not Version.satisfiesMinVersion("2.0.0"), "does not satisfy 2.0.0")
end)

Harness.test("FixedTimestep: 20 / 60 / 240 FPS invariance and 150ms stutter clamp", function()
	local cfg = Physics.DEFAULT_TIMESTEP
	local rates = { 20, 60, 240 }
	local finalPositions: { number } = {}
	local stepCounts: { number } = {}

	for idx, fps in rates do
		local pos = 0
		local vel = 0
		local accel = 4.0
		local frames = Harness.buildFrameSequence(fps, 2.0)
		local steps = Harness.runFixedTimestep(
			cfg.stepSeconds,
			cfg.maxFrameDt,
			cfg.maxSubstepsPerFrame,
			frames,
			function(dt)
				vel += accel * dt
				pos += vel * dt
			end
		)
		Harness.assertFinite(pos, string.format("pos@%d", fps))
		finalPositions[idx] = pos
		stepCounts[idx] = steps
	end

	Harness.assertEqual(stepCounts[1], 120, "20fps exact 120 steps in 2s")
	Harness.assertEqual(stepCounts[2], 120, "60fps exact 120 steps in 2s")
	Harness.assertEqual(stepCounts[3], 120, "240fps exact 120 steps in 2s")
	Harness.assertNear(finalPositions[1], finalPositions[2], 1e-9, "20fps vs 60fps")
	Harness.assertNear(finalPositions[2], finalPositions[3], 1e-9, "60fps vs 240fps")

	local stutterSteps = Harness.runFixedTimestep(
		cfg.stepSeconds,
		cfg.maxFrameDt,
		cfg.maxSubstepsPerFrame,
		{ 0.15, 0.25, 1.0 },
		function(_dt) end
	)
	Harness.assertTrue(
		stutterSteps <= cfg.maxSubstepsPerFrame * 3,
		"stutter clamped by maxFrameDt and maxSubstepsPerFrame"
	)
end)

Harness.test(
	"HotPath Perf: 5,000 Units iterations within p95 <= 0.05 ms and <= 128 KB GC",
	function()
		local sink = 0
		local bench = Harness.benchmarkHotPath("UnitsHotPath", 5000, function(i)
			local v = Units.kmhToMs(100 + (i % 60))
			local s = Units.metersToStuds(v * (1 / 60))
			sink += s
		end, 0.05, 128)
		Harness.assertFinite(sink, "benchmark sink")
		print(
			string.format(
				"[BENCH] %s: mean=%.5f ms p95=%.5f ms max=%.5f ms gcDelta=%.2f KB",
				bench.label,
				bench.meanMs,
				bench.p95Ms,
				bench.maxMs,
				bench.gcDeltaKb
			)
		)
	end
)

SuspensionTests.register(Harness)
TirePowertrainTests.register(Harness)
TireRateTests.register(Harness)
SimcadePhysicsTests.register(Harness)
MultiplayerTests.register(Harness)
SdkTests.register(Harness)
DashboardFormatTests.register(Harness)
FrameRateVerdictTests.register(Harness)
MultiFpsVerdictTests.register(Harness)
WheelContactTests.register(Harness)
StepTraversalTests.register(Harness)
VehicleTests.register()
PropertyTests.register()
VersionTests.register(Harness)
BugHunterTests.register(Harness)
MagicFormula61Tests.register(Harness)
KinematicsDeformTests.register(Harness)
AeroBallastTests.register(Harness)
IgnitionPluginTests.register(Harness)
TireEnvThermalTests.register(Harness)
DrivetrainBrakesTests.register(Harness)
TireFeedbackTests.register(Harness)
NextGenRuntimeTests.register(Harness)
MultiplayerSoakTests.register(Harness)
StarterPluginTests.register(Harness)

Harness.runAll()
