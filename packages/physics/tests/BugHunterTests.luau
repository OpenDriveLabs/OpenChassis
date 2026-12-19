--!strict
-- Adversarial stress, fuzz, and invariant tests executed headless in Lune.
-- Catches NaN/Inf, unbounded forces, frame-rate drift, and extreme-input explosions
-- before anything reaches Roblox Studio.

local Physics = require("../src")
local Vehicle = require("./sim/Vehicle")

local BugHunterTests = {}

local function assertAllFinite(vals: { number }, label: string)
	for i, v in vals do
		if v ~= v or v == math.huge or v == -math.huge then
			error(string.format("%s[%d] non-finite: %s", label, i, tostring(v)), 2)
		end
	end
end

function BugHunterTests.register(Harness: any)
	Harness.test(
		"BugHunter: multi-rate determinism across 15 / 20 / 30 / 60 / 120 / 240 / 360 Hz",
		function()
			local cfg = Physics.DEFAULT_TIMESTEP
			local rates = { 15, 20, 30, 60, 120, 240, 360 }
			local baselinePos: number? = nil
			local baselineVel: number? = nil
			for _, hz in rates do
				local pos = 0
				local vel = 0
				local frames = Harness.buildFrameSequence(hz, 3.0)
				Harness.runFixedTimestep(
					cfg.stepSeconds,
					cfg.maxFrameDt,
					cfg.maxSubstepsPerFrame,
					frames,
					function(dt)
						local drag = -0.02 * vel * math.abs(vel)
						vel += (5.0 + drag) * dt
						pos += vel * dt
					end
				)
				assertAllFinite({ pos, vel }, string.format("rate@%d", hz))
				if baselinePos == nil or baselineVel == nil then
					baselinePos = pos
					baselineVel = vel
				else
					Harness.assertNear(
						pos,
						baselinePos,
						1e-6,
						string.format("pos@%d vs baseline", hz)
					)
					Harness.assertNear(
						vel,
						baselineVel,
						1e-6,
						string.format("vel@%d vs baseline", hz)
					)
				end
			end
		end
	)

	Harness.test(
		"BugHunter: suspension & tire reject extreme dt, NaN normals, and zero/huge loads",
		function()
			local tune: Physics.SuspensionCornerTune = {
				naturalFrequencyHz = 1.6,
				dampingRatioBump = 0.55,
				dampingRatioRebound = 0.85,
				restLengthMeters = 0.45,
				bumpStopRatio = 0.8,
				bumpStopStiffnessRatio = 4.0,
			}
			local cal = Physics.Suspension.calibrateCorner(375, tune, 9.81)
			local extremeInputs = {
				{
					grounded = true,
					hitDistanceMeters = 0.0,
					compressionVelocityMs = 50,
					surfaceNormalDotUp = 1,
				},
				{
					grounded = true,
					hitDistanceMeters = -2.0,
					compressionVelocityMs = -50,
					surfaceNormalDotUp = 0.6,
				},
				{
					grounded = true,
					hitDistanceMeters = 0.2,
					compressionVelocityMs = 0,
					surfaceNormalDotUp = 0 / 0,
				},
				{
					grounded = true,
					hitDistanceMeters = 0.2,
					compressionVelocityMs = 10,
					surfaceNormalDotUp = -1,
				},
				{
					grounded = false,
					hitDistanceMeters = 0 / 0,
					compressionVelocityMs = 0,
					surfaceNormalDotUp = 1,
				},
			}
			for idx, dt in { 0, 1e-5, 1 / 60, 0.25, 1.0 } do
				for j, inp in extremeInputs do
					local out = Physics.Suspension.solveCorner(cal, tune, inp, dt)
					assertAllFinite({
						out.compressionMeters,
						out.springForceN,
						out.damperForceN,
						out.bumpStopForceN,
						out.normalForceN,
						out.supportWeight,
					}, string.format("susp dt#%d inp#%d", idx, j))
					Harness.assertTrue(
						out.normalForceN >= 0,
						"suspension normalForceN non-negative"
					)
				end
			end

			local tireTune = require("./PropertyGen").defaultTune.Simcade.pacejkaTire
			local extremeLoads = { 0, -500, 1, 3600, 500000 }
			for li, load in extremeLoads do
				for di, dt in { 0, 1 / 240, 1 / 60, 0.25 } do
					local res = Physics.PacejkaTire.solveCorner(tireTune, {
						grounded = load > 0,
						normalForceN = load,
						cornerMassKg = 375,
						wheelRadiusMeters = 0.34,
						vLongMs = 83.33, -- 300 km/h
						vLatMs = 20,
						wheelOmegaRadSec = 300,
						camberRad = 0.5,
						surfaceGripScale = 1.2,
						surfaceStiffnessScale = 1.0,
						surfaceRollingScale = 1.0,
						driveTorqueNm = 5000,
						brakeTorqueNm = 4000,
					}, dt)
					assertAllFinite({
						res.fxN,
						res.fyN,
						res.wheelOmegaNextRadSec,
						res.slipRatio,
						res.slipAngleRad,
						res.effectiveMu,
						res.gripUtilization,
					}, string.format("tire load#%d dt#%d", li, di))
				end
			end
		end
	)

	Harness.test(
		"BugHunter: steep 45-degree slope hold & 300 km/h curb impact stay bounded",
		function()
			local slopeRad = math.rad(45)
			local steepCar = Vehicle.new({
				normal = vector.create(0, math.cos(slopeRad), math.sin(slopeRad)),
			})
			for _ = 1, 120 do
				Vehicle.step(
					steepCar,
					{ throttle = 0, brake = 1, steer = 0, manual = true, park = true },
					1 / 60
				)
			end
			assertAllFinite({
				steepCar.body.position.x,
				steepCar.body.position.y,
				steepCar.body.position.z,
				steepCar.body.velocity.x,
				steepCar.body.velocity.y,
				steepCar.body.velocity.z,
			}, "steep45")
			Harness.assertTrue(
				vector.magnitude(steepCar.body.velocity) < 5.0,
				"45 deg braked velocity bounded"
			)

			-- 300 km/h impact into a 0.15 m curb step
			local curbRoad = {
				normal = vector.create(0, 1, 0),
				boxes = {
					{ x0 = -100, x1 = 500, y0 = -1, y1 = 0 },
					{ x0 = 10, x1 = 500, y0 = -1, y1 = 0.15 },
				},
			}
			local fastCar = Vehicle.new(curbRoad :: any, Physics.Units.kmhToMs(300))
			local maxSpeed = Physics.Units.kmhToMs(300)
			for _ = 1, 90 do
				Vehicle.step(fastCar, { throttle = 0, brake = 0, steer = 0 }, 1 / 60)
				local speed = vector.magnitude(fastCar.body.velocity)
				Harness.assertFinite(speed, "curb300 speed")
				Harness.assertTrue(
					speed < maxSpeed * 1.15,
					"300 km/h curb hit must not inject runaway energy"
				)
			end
		end
	)

	Harness.test(
		"BugHunter: full-lock throttle + brake + steering fuzz (600 steps, zero NaN/explosion)",
		function()
			local car = Vehicle.new({ normal = vector.create(0, 1, 0) }, 15)
			local rng = Harness.createRng(20261219)
			for step = 1, 600 do
				local input: Vehicle.Input = {
					throttle = rng:nextFloat(),
					brake = rng:nextFloat(),
					steer = rng:nextRange(-1, 1),
					park = step % 150 > 120,
				}
				local dt = if step % 30 == 0 then 1 / 20 else 1 / 60
				Vehicle.step(car, input, dt)
				local speed = vector.magnitude(car.body.velocity)
				Harness.assertFinite(speed, string.format("fuzz step#%d speed", step))
				Harness.assertTrue(
					speed < 150,
					string.format("fuzz step#%d runaway speed %.2f", step, speed)
				)
				Harness.assertFinite(car.body.up.y, string.format("fuzz step#%d up.y", step))
			end
		end
	)

	Harness.test("BugHunter: WheelContact NaN and zero-vector safety", function()
		Harness.assertEqual(Physics.WheelContact.normalWeight(0 / 0), 0, "NaN normalWeight")
		Harness.assertEqual(Physics.WheelContact.envelopeWeight(0 / 0), 0, "NaN envelopeWeight")
		Harness.assertEqual(Physics.WheelContact.supportCosine(0 / 0, 1), 0, "NaN supportCosine")
		local dx, dy, dz = Physics.WheelContact.supportDirection(true, 0, 0, 0)
		assertAllFinite({ dx, dy, dz }, "zero supportDirection")
		Harness.assertEqual(dy, 1, "zero normal falls back to world up")
		local state, weight = Physics.WheelContact.classify(1, 0 / 0, 0.45)
		Harness.assertEqual(state, Physics.WheelContact.AIRBORNE, "NaN travel is AIRBORNE")
		Harness.assertEqual(weight, 0, "NaN travel weight is 0")
	end)
end

return table.freeze(BugHunterTests)
