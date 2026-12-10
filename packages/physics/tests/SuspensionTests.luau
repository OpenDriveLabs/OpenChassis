--!strict

local FixedTimestep = require("../src/FixedTimestep")
local Physics = require("../src")
local Suspension = require("../src/Suspension")
local Units = require("../src/Units")

local DEFAULT_CORNER_TUNE: Suspension.SuspensionCornerTune = {
	naturalFrequencyHz = 2.0,
	dampingRatioBump = 0.45,
	dampingRatioRebound = 0.65,
	restLengthMeters = 0.42,
	bumpStopRatio = 0.82,
	bumpStopStiffnessRatio = 6.0,
}

local function makeInput(
	grounded: boolean,
	hitDistM: number,
	compVelMs: number,
	dotUp: number?
): Suspension.CornerInput
	return {
		grounded = grounded,
		hitDistanceMeters = hitDistM,
		compressionVelocityMs = compVelMs,
		surfaceNormalDotUp = dotUp or 1.0,
	}
end

local function simulateDropAtFps(fps: number, durationSec: number): (number, number, number)
	local cfg = Physics.DEFAULT_TIMESTEP
	local acc = FixedTimestep.create()
	local totalMassKg = 1440
	local frontMass, rearMass = Suspension.computeCornerMasses(totalMassKg, 0.44, 2, 2)
	local calFront = Suspension.calibrateCorner(frontMass, DEFAULT_CORNER_TUNE)
	local calRear = Suspension.calibrateCorner(rearMass, DEFAULT_CORNER_TUNE)

	local restLen = DEFAULT_CORNER_TUNE.restLengthMeters
	local mountHeight = 1.0 + restLen
	local verticalVel = 0
	local peakCompression = 0
	local out: Suspension.CornerOutput = {
		grounded = false,
		bottomedOut = false,
		compressionMeters = 0,
		compressionRatio = 0,
		wheelTravelMeters = restLen,
		springForceN = 0,
		damperForceN = 0,
		bumpStopForceN = 0,
		normalForceN = 0,
		normalImpulseNs = 0,
		supportWeight = 0,
	}

	local frameDt = 1 / fps
	local frameCount = math.floor(durationSec * fps + 0.5)
	for _ = 1, frameCount do
		FixedTimestep.advance(acc, cfg, frameDt, function(dt: number)
			local hitDist = mountHeight
			local grounded = hitDist <= restLen
			local input = makeInput(grounded, hitDist, -verticalVel, 1.0)

			local totalForceN = 0
			for i = 1, 4 do
				local cal = if i <= 2 then calFront else calRear
				Suspension.solveCornerInto(cal, DEFAULT_CORNER_TUNE, input, dt, out)
				totalForceN += out.normalForceN
				if out.compressionMeters > peakCompression then
					peakCompression = out.compressionMeters
				end
			end

			local netAccel = (totalForceN / totalMassKg) - Units.GRAVITY_EARTH_MS2
			verticalVel += netAccel * dt
			mountHeight += verticalVel * dt
		end)
	end

	return mountHeight, verticalVel, peakCompression
end

local function register(Harness: any)
	Harness.test("Suspension: mass-invariant corner calibration & static sag", function()
		local c800 = Suspension.calibrateCorner(200, DEFAULT_CORNER_TUNE)
		local c1440 = Suspension.calibrateCorner(360, DEFAULT_CORNER_TUNE)
		local c2800 = Suspension.calibrateCorner(700, DEFAULT_CORNER_TUNE)

		Harness.assertNear(c800.staticSagMeters, c1440.staticSagMeters, 1e-9, "800 vs 1440 sag")
		Harness.assertNear(c1440.staticSagMeters, c2800.staticSagMeters, 1e-9, "1440 vs 2800 sag")

		local omega = Units.TWO_PI * DEFAULT_CORNER_TUNE.naturalFrequencyHz
		local expectedSag = Units.GRAVITY_EARTH_MS2 / (omega * omega)
		Harness.assertNear(c1440.staticSagMeters, expectedSag, 1e-9, "analytical staticSag")
		Harness.assertNear(c1440.stiffnessNm, 360 * omega * omega, 1e-6, "stiffness formula")
		Harness.assertNear(
			c1440.dampingBumpNsm,
			2 * DEFAULT_CORNER_TUNE.dampingRatioBump * 360 * omega,
			1e-6,
			"bump damping formula"
		)
	end)

	Harness.test(
		"Suspension: equilibrium, airborne, rebound clamp, steep normal, and bump stop",
		function()
			local cal = Suspension.calibrateCorner(360, DEFAULT_CORNER_TUNE)
			local dt = 1 / 60

			-- Static equilibrium: Fz equals corner weight
			local eqHit = DEFAULT_CORNER_TUNE.restLengthMeters - cal.staticSagMeters
			local eq =
				Suspension.solveCorner(cal, DEFAULT_CORNER_TUNE, makeInput(true, eqHit, 0), dt)
			Harness.assertNear(
				eq.normalForceN,
				360 * Units.GRAVITY_EARTH_MS2,
				1e-4,
				"equilibrium Fz"
			)

			-- Airborne: zero force, full droop
			local air =
				Suspension.solveCorner(cal, DEFAULT_CORNER_TUNE, makeInput(false, 0.5, -2.0), dt)
			Harness.assertEqual(air.grounded, false, "airborne grounded")
			Harness.assertEqual(air.normalForceN, 0, "airborne Fz")
			Harness.assertNear(
				air.wheelTravelMeters,
				DEFAULT_CORNER_TUNE.restLengthMeters,
				1e-9,
				"airborne droop"
			)

			-- Fast rebound: normal force is unilateral (>= 0)
			local reb = Suspension.solveCorner(
				cal,
				DEFAULT_CORNER_TUNE,
				makeInput(true, DEFAULT_CORNER_TUNE.restLengthMeters - 0.02, -5.0),
				dt
			)
			Harness.assertTrue(reb.normalForceN >= 0, "unilateral rebound clamp")

			-- Steep surface (spec wheel-contact-edge-force §3.3): no load at normal·up <= 0.25,
			-- a linear support weight up to 0.50 and full load at or above it.
			local wall = Suspension.solveCorner(
				cal,
				DEFAULT_CORNER_TUNE,
				makeInput(true, eqHit, 0, 0.25),
				dt
			)
			Harness.assertEqual(wall.normalForceN, 0, "steep wall zero normal force")
			Harness.assertEqual(wall.grounded, false, "c = 0.25 is not support")

			local edge47 = Suspension.solveCorner(
				cal,
				DEFAULT_CORNER_TUNE,
				makeInput(true, eqHit, 0, 0.47),
				dt
			)
			Harness.assertNear(
				edge47.normalForceN,
				eq.normalForceN * 0.88,
				1e-6,
				"edge at c = 0.47 carries 0.88x the static load"
			)
			for _, c in { 0.5, 0.7071, 1.0 } do
				local edge = Suspension.solveCorner(
					cal,
					DEFAULT_CORNER_TUNE,
					makeInput(true, eqHit, 0, c),
					dt
				)
				Harness.assertNear(
					edge.normalForceN,
					eq.normalForceN,
					1e-6,
					string.format("edge at c = %.4f carries the full static load", c)
				)
			end

			-- Deep compression & bottomedOut flag
			local deepHit = DEFAULT_CORNER_TUNE.restLengthMeters * 0.05
			local deep =
				Suspension.solveCorner(cal, DEFAULT_CORNER_TUNE, makeInput(true, deepHit, 0), dt)
			Harness.assertTrue(deep.bumpStopForceN > 0, "bump stop engages")
			Harness.assertTrue(not deep.bottomedOut, "5% travel not bottomedOut")
			Harness.assertTrue(
				deep.normalForceN > deep.springForceN,
				"bump stop adds to normal force"
			)

			local bottomed =
				Suspension.solveCorner(cal, DEFAULT_CORNER_TUNE, makeInput(true, 0, 5.0), dt)
			Harness.assertTrue(bottomed.bottomedOut, "hitDistance=0 flags bottomedOut")
			Harness.assertTrue(
				math.abs(bottomed.damperForceN * dt) < cal.cornerMassKg * 5.0,
				"hard bottom-out remains strictly energy-capped"
			)
		end
	)

	Harness.test("Suspension: direct 20 FPS & 10 FPS stutter energy-capped damping", function()
		local highDampTune: Suspension.SuspensionCornerTune = {
			naturalFrequencyHz = 2.0,
			dampingRatioBump = 1.5,
			dampingRatioRebound = 1.5,
			restLengthMeters = 0.42,
			bumpStopRatio = 0.82,
			bumpStopStiffnessRatio = 6.0,
		}
		local cal = Suspension.calibrateCorner(360, highDampTune)

		for _, dt in { 1 / 20, 1 / 10 } do
			local compVel = 4.0
			local res =
				Suspension.solveCorner(cal, highDampTune, makeInput(true, 0.25, compVel), dt)
			local damperImpulse = math.abs(res.damperForceN * dt)
			local maxMomentum = cal.cornerMassKg * compVel
			Harness.assertTrue(
				damperImpulse < maxMomentum,
				string.format("damper impulse capped at dt=%.3f", dt)
			)
			Harness.assertFinite(res.normalForceN, "finite normalForceN under stutter")
		end
	end)

	Harness.test("Suspension: 20 / 60 / 240 FPS FixedTimestep drop & settle invariance", function()
		local h20, v20, p20 = simulateDropAtFps(20, 3.0)
		local h60, v60, p60 = simulateDropAtFps(60, 3.0)
		local h240, v240, p240 = simulateDropAtFps(240, 3.0)

		local cal = Suspension.calibrateCorner(360, DEFAULT_CORNER_TUNE)
		local expectedMountY = DEFAULT_CORNER_TUNE.restLengthMeters - cal.staticSagMeters

		Harness.assertNear(h60, expectedMountY, 0.002, "settled height matches static sag")
		Harness.assertTrue(math.abs(v60) < 0.01, "settled vertical velocity < 0.01 m/s")
		Harness.assertNear(h20, h60, 1e-6, "20fps vs 60fps height")
		Harness.assertNear(h60, h240, 1e-6, "60fps vs 240fps height")
		Harness.assertNear(v20, v60, 1e-6, "20fps vs 60fps velocity")
		Harness.assertNear(v60, v240, 1e-6, "60fps vs 240fps velocity")
		Harness.assertNear(p20, p60, 1e-6, "20fps vs 60fps peak compression")
		Harness.assertNear(p60, p240, 1e-6, "60fps vs 240fps peak compression")
	end)

	Harness.test(
		"HotPath Perf: 5,000 x 4-corner Suspension.solveCornerInto within p95 <= 0.05 ms",
		function()
			local cal = Suspension.calibrateCorner(360, DEFAULT_CORNER_TUNE)
			local input = makeInput(true, 0.34, 0.25, 1.0)
			local out: Suspension.CornerOutput = {
				grounded = false,
				bottomedOut = false,
				compressionMeters = 0,
				compressionRatio = 0,
				wheelTravelMeters = 0,
				springForceN = 0,
				damperForceN = 0,
				bumpStopForceN = 0,
				normalForceN = 0,
				normalImpulseNs = 0,
				supportWeight = 0,
			}
			local sink = 0
			local bench = Harness.benchmarkHotPath("Suspension4CornerStep", 5000, function()
				for _ = 1, 4 do
					Suspension.solveCornerInto(cal, DEFAULT_CORNER_TUNE, input, 1 / 60, out)
					sink += out.normalImpulseNs
				end
			end, 0.05, 128)
			Harness.assertFinite(sink, "suspension benchmark sink")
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
end

return table.freeze({
	register = register,
})
