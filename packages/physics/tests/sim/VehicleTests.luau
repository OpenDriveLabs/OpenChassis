--!strict
-- Absolute DriveBench limits and independent max-minus-min checks (vehicle-sim.md §4).

local Assists = require("../../src/Assists")
local Body = require("./Body")
local Coast = require("./Coast")
local Default = require("../PropertyGen").defaultTune
local Harness = require("../Harness")
local Powertrain = require("../../src/Powertrain")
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

local function registerIssue66Checks()
	local pt = Default.BasicPowertrain
	local assistsTune = Default.Simcade.assists
	Harness.test(
		"VehicleSim: launch/TCS deep slip cut and rate-consistent recovery (#66)",
		function()
			local aOut = Assists.createOutput(4)
			Assists.evaluateInto(assistsTune, {
				speedMs = 2,
				forwardSpeedMs = 2,
				yawRateRadSec = 0,
				steerAngleRad = 0,
				wheelbaseMeters = Body.wheelbase,
				throttleInput = 1,
				brakeInput = 0,
				gear = 1,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { 3.0, 3.0, 0.05, 0.05 },
			}, aOut)
			Harness.assertTrue(
				aOut.launchActive and aOut.throttleScale < 0.25 and aOut.throttleScale >= 0.05,
				"deep wheelspin attenuates below the 0.45 knee for recovery"
			)

			-- 20 Hz vs 240 Hz ramp and recovery stay rate-consistent under held inputs.
			local impulse20, impulse240 = 0, 0
			for _, hz in { 20, 240 } do
				local st = Powertrain.createState(pt)
				local total = 0
				local dt = 1 / hz
				for i = 1, hz * 0.2 do
					local t = i / hz
					local mult = if t > 0.1 and t <= 0.15 then 0.2 else 1.0
					local out = Powertrain.step(st, pt, {
						rawThrottle = 1,
						rawBrake = 0,
						forwardSpeedMs = 2,
						driveWheelAvgRadSec = 6,
						autoMode = true,
						transMode = "Auto",
						torqueMultiplier = mult,
						launchControlActive = true,
						launchRpm = assistsTune.launchRpm,
						pBrake = false,
						clutchHeld = false,
						shiftUpQueued = false,
						shiftDownQueued = false,
						isOn = true,
					}, dt)
					total += out.wheelDriveTorqueNm * dt
				end
				if hz == 20 then
					impulse20 = total
				else
					impulse240 = total
				end
			end
			Harness.assertNear(impulse20, impulse240, 20, "20 vs 240 Hz drive torque impulse")

			-- Completing a 50 ms DCT shift at 20 Hz must not immediately double-shift 2 -> 3.
			local dct = Powertrain.createState(pt)
			dct.rpm = pt.shiftUpRpm + 200
			dct.throttleSmoothed = 1
			dct.throttleOut = 1
			local dctIn: Powertrain.PowertrainInput = {
				rawThrottle = 1,
				rawBrake = 0,
				forwardSpeedMs = 15,
				driveWheelAvgRadSec = 55,
				autoMode = true,
				transMode = "DCT",
				torqueMultiplier = 1,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}
			Powertrain.step(dct, pt, dctIn, 1 / 20)
			local afterDct = Powertrain.step(dct, pt, dctIn, 1 / 20)
			Harness.assertEqual(
				afterDct.gear,
				2,
				"20 Hz DCT lands in 2nd gear without double-shift"
			)
			Harness.assertEqual(afterDct.shifting, false, "20 Hz DCT finishes 1->2 cleanly")
		end
	)
end

local function register()
	registerIssue66Checks()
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
	scenario("StraightAcceleration", Scenarios.acceleration, function(m)
		return { peak = m.peak > 40, distance = m.distance > 15, upright = m.minUp > 0.95 }
	end, { peak = 3, distance = 1.5 })
	scenario("BrakeToStop", Scenarios.stop, function(m)
		return { peak = m.peak > 25, stopped = m.speed <= 0.5, upright = m.minUp > 0.95 }
	end, { peak = 3, entry = 3, distance = 1.5, speed = 0.1 })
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
	end, { drift = 0.02, speed = 0.1 })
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
