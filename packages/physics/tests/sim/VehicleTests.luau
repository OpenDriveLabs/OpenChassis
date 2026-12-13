--!strict
-- Absolute DriveBench limits and independent max-minus-min checks (vehicle-sim.md §4).

local Body = require("./Body")
local Coast = require("./Coast")
local Harness = require("../Harness")
local Scenarios = require("./Scenarios")
local Units = require("../../src/Units")

type Metrics = { [string]: number }
type Expected = { issue: number, checks: { [string]: boolean } }
local rates = { 20, 60, 120, 240 }

local function scenario(
	name: string,
	run: (number) -> Metrics,
	checks: (Metrics) -> { [string]: boolean },
	limits: Metrics,
	expected: Expected?
)
	Harness.test("VehicleSim: " .. name, function()
		local low, high = {}, {}
		local failures: { string } = {}
		local known: { string } = {}
		local function record(key: string, message: string)
			local target = if expected and expected.checks[key] then known else failures
			table.insert(target, message)
		end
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
			for key, passed in checks(m) do
				if not passed then
					record(key, `{key} failed at {hz} Hz`)
				end
			end
		end
		print(string.format("[SIM] %s %.3f s", name, os.clock() - start))
		for key, limit in limits do
			local spread = high[key] - low[key]
			if spread > limit then
				record(key .. "Spread", `{key} spread {spread} > {limit}`)
			end
		end
		Harness.assertTrue(#failures == 0, table.concat(failures, " | "))
		if expected then
			assert(
				#known > 0,
				`[XPASS] {name} now passes, remove expectation for #{expected.issue}`
			)
			print(`[XFAIL] {name} #{expected.issue} {table.concat(known, " | ")}`)
		end
	end)
end

-- One frame with held force and torque must match twelve individual worldsteps.
local function heldFrame(hz: number): Body.State
	local b = Body.new(vector.create(0, 1, 0), 0)
	for _ = 1, hz / 20 do
		Body.apply(b, vector.create(1, 0, -1), vector.create(3000, 9000, -4000))
		Body.advance(b, 1 / hz)
	end
	return b
end

local function register()
	Harness.test("VehicleSim: held forces advance at 240 Hz", function()
		local reference = heldFrame(240)
		for _, hz in rates do
			local b = heldFrame(hz)
			Harness.assertNear(
				vector.magnitude(b.position - reference.position),
				0,
				1e-6,
				`position {hz}`
			)
			Harness.assertNear(vector.magnitude(b.up - reference.up), 0, 1e-6, `up {hz}`)
			Harness.assertNear(
				vector.magnitude(b.forward - reference.forward),
				0,
				1e-6,
				`forward {hz}`
			)
		end
	end)
	scenario("RestStability", Scenarios.rest, function(m)
		return { distance = m.distance < 0.5, upright = m.minUp > 0.98 }
	end, { distance = 0.01 })
	scenario(
		"StraightAcceleration",
		Scenarios.acceleration,
		function(m)
			return { peak = m.peak > 40, distance = m.distance > 15, upright = m.minUp > 0.95 }
		end,
		{ peak = 3, distance = 1.5 },
		{ issue = 66, checks = { peakSpread = true, distanceSpread = true } }
	)
	scenario(
		"BrakeToStop",
		Scenarios.stop,
		function(m)
			return { peak = m.peak > 25, stopped = m.speed <= 0.5, upright = m.minUp > 0.95 }
		end,
		{ peak = 3, entry = 3, distance = 1.5, speed = 0.1 },
		{ issue = 66, checks = { peakSpread = true, entrySpread = true, distanceSpread = true } }
	)
	scenario("MatchedBrakeToStop", Scenarios.matchedStop, function(m)
		return { stopped = m.speed <= 0.5, upright = m.minUp > 0.95 }
	end, { distance = 1.5, speed = 0.1 })
	scenario("StepSteerLeftRight", Scenarios.steer, function(m)
		return {
			left = m.left < -10,
			right = m.right > 10,
			latG = m.latG > 0.15,
			upright = m.minUp > 0.95,
		}
	end, { left = 10, right = 10, latG = 0.2 })
	scenario("SlopeHold", Scenarios.hold, function(m)
		return {
			drift = m.drift <= 0.05,
			speed = m.speed < Units.msToKmh(0.05),
			upright = m.minUp > 0.85,
		}
	end, { drift = 0.02, speed = 0.1 }, { issue = 65, checks = { drift = true } })
	scenario("ObstacleStepCoastLowSpeed", Coast.run, function(m)
		return {
			flatEnd = m.flatEnd <= 6.3,
			contact = m.frames >= 3,
			excess = m.excess <= 0.5,
			peak = m.peak <= 6.5,
			drive = m.drive <= 1,
			flatDrive = m.flatDrive <= 1,
			rise = m.rise <= 0.85,
			upright = m.minUp > 0.90,
		}
	end, { excess = 0.1, endKmh = 0.1 })
end

return table.freeze({ register = register })
