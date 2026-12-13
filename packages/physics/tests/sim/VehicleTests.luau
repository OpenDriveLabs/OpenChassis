--!strict
-- Absolute DriveBench limits and independent max-minus-min checks (vehicle-sim.md §4).

local Coast = require("./Coast")
local Harness = require("../Harness")
local Scenarios = require("./Scenarios")
local Units = require("../../src/Units")

type Metrics = { [string]: number }
local rates = { 20, 60, 120, 240 }

local function scenario(
	name: string,
	run: (number) -> Metrics,
	passes: (Metrics) -> boolean,
	limits: Metrics
)
	Harness.test("VehicleSim: " .. name, function()
		local low, high = {}, {}
		local failures: { string } = {}
		local start = os.clock()
		for _, hz in rates do
			local m = run(hz)
			local values = {}
			for key, value in m do
				Harness.assertFinite(value, `{name} {key} at {hz} Hz`)
				low[key] = math.min(low[key] or math.huge, value)
				high[key] = math.max(high[key] or -math.huge, value)
				table.insert(values, string.format("%s=%.6f", key, value))
			end
			table.sort(values)
			local line = `{name} {hz} Hz {table.concat(values, " ")}`
			print("[SIM] " .. line)
			if not passes(m) then
				table.insert(failures, "absolute limit failed: " .. line)
			end
		end
		print(string.format("[SIM] %s %.3f s", name, os.clock() - start))
		for key, limit in limits do
			local spread = high[key] - low[key]
			if spread > limit then
				table.insert(failures, `{key} spread {spread} > {limit}`)
			end
		end
		Harness.assertTrue(#failures == 0, table.concat(failures, " | "))
	end)
end

local function register()
	scenario("RestStability", Scenarios.rest, function(m)
		return m.distance < 0.5 and m.minUp > 0.98
	end, { distance = 0.01 })
	scenario("StraightAcceleration", Scenarios.acceleration, function(m)
		return m.peak > 40 and m.distance > 15 and m.minUp > 0.95
	end, { peak = 3, distance = 1.5 })
	scenario("BrakeToStop", Scenarios.stop, function(m)
		return m.peak > 25 and m.speed <= 0.5 and m.minUp > 0.95
	end, { peak = 3, entry = 3, distance = 1.5, speed = 0.1 })
	scenario("MatchedBrakeToStop", Scenarios.matchedStop, function(m)
		return m.speed <= 0.5 and m.minUp > 0.95
	end, { distance = 1.5, speed = 0.1 })
	scenario("StepSteerLeftRight", Scenarios.steer, function(m)
		return m.left < -10 and m.right > 10 and m.latG > 0.15 and m.minUp > 0.95
	end, { left = 10, right = 10, latG = 0.2 })
	scenario("SlopeHold", Scenarios.hold, function(m)
		return m.drift <= 0.05 and m.speed < Units.msToKmh(0.05) and m.minUp > 0.85
	end, { drift = 0.02, speed = 0.1 })
	scenario("ObstacleStepCoastLowSpeed", Coast.run, function(m)
		return m.flatEnd <= 6.3
			and m.frames >= 3
			and m.excess <= 0.5
			and m.peak <= 6.5
			and m.drive <= 1
			and m.flatDrive <= 1
			and m.rise <= 0.85
			and m.minUp > 0.90
	end, { excess = 0.1, endKmh = 0.1 })
end

return table.freeze({ register = register })
