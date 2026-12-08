--!strict

local FixedTimestep = require("../src/FixedTimestep")
local Physics = require("../src")
local Powertrain = require("../src/Powertrain")
local Steering = require("../src/Steering")
local Tire = require("../src/Tire")
local Units = require("../src/Units")

local DEFAULT_TIRE_TUNE: Tire.BasicTireTune = {
	gripMu = 1.20,
	corneringStiffnessNorm = 11.0,
	rollingResistanceCoeff = 0.015,
	lowSpeedThresholdMs = 2.5,
	lowSpeedLatDampingRate = 12.0,
	restLongDampingRate = 6.0,
}

local DEFAULT_STEER_TUNE: Steering.BasicSteeringTune = {
	maxSteerDeg = 34,
	ackermannFactor = 1.0,
	steerDecaySpeedMs = 70,
	minSteerRatio = 0.25,
	steerRatePerSec = 3.2,
	returnRatePerSec = 6.0,
	steerSpeedDecayMs = 70,
	minSteerSpeedRatio = 0.55,
}

local DEFAULT_POWERTRAIN_TUNE: Powertrain.BasicPowertrainTune = {
	idleRpm = 900,
	peakTorqueRpm = 3500,
	redlineRpm = 7500,
	shiftUpRpm = 7000,
	shiftDownRpm = 3200,
	revBounceRpm = 200,
	idleTorqueNm = 260,
	peakTorqueNm = 460,
	redlineTorqueNm = 310,
	finalDrive = 3.621,
	gearRatios = { 3.927, 2.454, 1.785, 1.413, 1.101, 0.893 },
	reverseRatio = 3.20,
	drivetrainEfficiency = 0.88,
	shiftDurationSec = 0.15,
	driveBias = 0.6,
	maxBrakeTorqueNm = 7000,
	brakeBias = 0.65,
	maxPBrakeTorqueNm = 3500,
	pBrakeBias = 0,
	engineBrakeTorqueNm = 180,
	aeroDragFactor = 0.42,
	reverseSpeedLimitMs = 11.5,
	rpmResponseRate = 14.0,
	clutchEngageSpeedMs = 3.0,
	throttleRiseRate = 4.0,
	throttleFallRate = 10.0,
	brakeRiseRate = 8.0,
	brakeFallRate = 12.0,
}

local function makeTireInput(
	grounded: boolean,
	fz: number,
	vLong: number,
	vLat: number,
	driveTorque: number,
	brakeTorque: number
): Tire.TireCornerInput
	return {
		grounded = grounded,
		normalForceN = fz,
		cornerMassKg = 360,
		wheelRadiusMeters = 0.34,
		vLongMs = vLong,
		vLatMs = vLat,
		driveTorqueNm = driveTorque,
		brakeTorqueNm = brakeTorque,
	}
end

local function simulateVehicleAtFps(fps: number): (number, number, number)
	local cfg = Physics.DEFAULT_TIMESTEP
	local acc = FixedTimestep.create()
	local ptState = Powertrain.createState(DEFAULT_POWERTRAIN_TUNE)
	local ptOut = Powertrain.step(ptState, DEFAULT_POWERTRAIN_TUNE, {
		rawThrottle = 0,
		rawBrake = 0,
		forwardSpeedMs = 0,
		driveWheelAvgRadSec = 0,
		autoMode = true,
		pBrake = false,
		clutchHeld = false,
		shiftUpQueued = false,
		shiftDownQueued = false,
		isOn = true,
	}, 0)
	local tireOut: Tire.TireCornerOutput = {
		fxN = 0,
		fyN = 0,
		impulseLongNs = 0,
		impulseLatNs = 0,
		slipAngleRad = 0,
		gripUtilization = 0,
	}

	local massKg = 1440
	local cornerMassKg = 360
	local normalPerCorner = cornerMassKg * Units.GRAVITY_EARTH_MS2
	local radiusM = 0.34
	local vMs = 0
	local posM = 0
	local peakSpeedMs = 0

	local frameDt = 1 / fps
	-- 2.0 s full throttle, then 1.0 s full brake
	local totalFrames = math.floor(3.0 * fps + 0.5)
	for frame = 1, totalFrames do
		local tSec = frame * frameDt
		local rawT = if tSec <= 2.0 then 1 else 0
		local rawB = if tSec > 2.0 then 1 else 0
		FixedTimestep.advance(acc, cfg, frameDt, function(dt: number)
			Powertrain.step(ptState, DEFAULT_POWERTRAIN_TUNE, {
				rawThrottle = rawT,
				rawBrake = rawB,
				forwardSpeedMs = vMs,
				driveWheelAvgRadSec = math.abs(vMs) / radiusM,
				autoMode = true,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, dt, ptOut)

			local cornerDrive = ptOut.wheelDriveTorqueNm / 4
			local cornerBrake = (ptOut.serviceBrakeTorqueNm + ptOut.engineBrakeTorqueNm) / 4
			local totalFxN = 0
			for _ = 1, 4 do
				Tire.solveCornerInto(DEFAULT_TIRE_TUNE, {
					grounded = true,
					normalForceN = normalPerCorner,
					cornerMassKg = cornerMassKg,
					wheelRadiusMeters = radiusM,
					vLongMs = vMs,
					vLatMs = 0,
					driveTorqueNm = cornerDrive,
					brakeTorqueNm = cornerBrake,
				}, dt, tireOut)
				totalFxN += tireOut.fxN
			end

			local netForce = totalFxN + ptOut.aeroDragN
			vMs += (netForce / massKg) * dt
			posM += vMs * dt
			if vMs > peakSpeedMs then
				peakSpeedMs = vMs
			end
		end)
	end

	return posM, vMs, peakSpeedMs
end

local function register(Harness: any)
	Harness.test("Tire: 0 km/h rest micro-damping and 15 deg slope hill-hold", function()
		local vRest = 0.05
		local dt = 1 / 60
		for _ = 1, 60 do
			local out = Tire.solveCorner(
				DEFAULT_TIRE_TUNE,
				makeTireInput(true, 360 * Units.GRAVITY_EARTH_MS2, vRest, 0.02, 0, 0),
				dt
			)
			vRest += out.impulseLongNs / 360
		end
		Harness.assertTrue(math.abs(vRest) < 1e-3, "rest micro-damping decays velocity to zero")

		-- 15 degree slope hill-hold with parking brake
		local slopeRad = math.rad(15)
		local normalN = 360 * Units.GRAVITY_EARTH_MS2 * math.cos(slopeRad)
		local gravityDownSlope = 360 * Units.GRAVITY_EARTH_MS2 * math.sin(slopeRad)
		local vSlope = 0
		for _ = 1, 120 do
			vSlope += (gravityDownSlope / 360) * dt
			local out = Tire.solveCorner(
				DEFAULT_TIRE_TUNE,
				makeTireInput(true, normalN, vSlope, 0, 0, 1750),
				dt
			)
			vSlope += out.impulseLongNs / 360
		end
		Harness.assertTrue(
			math.abs(vSlope) < 0.05,
			"15 deg slope hill-hold velocity stays near zero"
		)
	end)

	Harness.test("Tire: 20 FPS braking energy cap, friction circle, and invalid guards", function()
		local dt20 = 1 / 20
		local vStart = 0.4
		local brakeOut =
			Tire.solveCorner(DEFAULT_TIRE_TUNE, makeTireInput(true, 3500, vStart, 0, 0, 5000), dt20)
		local vAfter = vStart + brakeOut.impulseLongNs / 360
		Harness.assertTrue(vAfter >= -1e-6, "20 FPS hard brake never reverses velocity sign")

		local satOut = Tire.solveCorner(
			DEFAULT_TIRE_TUNE,
			makeTireInput(true, 3500, 18.0, 8.0, 2000, 0),
			1 / 60
		)
		local maxGrip = DEFAULT_TIRE_TUNE.gripMu * 3500
		local forceMag = math.sqrt(satOut.fxN * satOut.fxN + satOut.fyN * satOut.fyN)
		Harness.assertTrue(forceMag <= maxGrip + 1e-4, "friction circle caps combined force")
		Harness.assertTrue(satOut.fyN < 0, "lateral force opposes +vLat")

		local airOut =
			Tire.solveCorner(DEFAULT_TIRE_TUNE, makeTireInput(false, 3500, 10, 2, 500, 0), 1 / 60)
		Harness.assertEqual(airOut.fxN, 0, "airborne fx == 0")
		Harness.assertEqual(airOut.fyN, 0, "airborne fy == 0")

		local badDtOut =
			Tire.solveCorner(DEFAULT_TIRE_TUNE, makeTireInput(true, 3500, 10, 2, 500, 0), 0)
		Harness.assertEqual(badDtOut.impulseLongNs, 0, "zero dt impulse == 0")
	end)

	Harness.test(
		"Steering: Ackermann geometry, speed decay, and 20/60/240 FPS invariance",
		function()
			local leftR, rightR = Steering.computeAckermannAngles(math.rad(20), 2.7, 1.6, 1.0)
			Harness.assertTrue(
				rightR > leftR and leftR > 0,
				"right turn: right inner > left outer > 0"
			)

			local leftL, rightL = Steering.computeAckermannAngles(-math.rad(20), 2.7, 1.6, 1.0)
			Harness.assertNear(leftL, -rightR, 1e-9, "Ackermann symmetry left vs right")
			Harness.assertNear(rightL, -leftR, 1e-9, "Ackermann symmetry outer vs inner")

			local pL, pR = Steering.computeAckermannAngles(math.rad(15), 2.7, 1.6, 0)
			Harness.assertNear(pL, math.rad(15), 1e-9, "parallel ackermannFactor=0 left")
			Harness.assertNear(pR, math.rad(15), 1e-9, "parallel ackermannFactor=0 right")

			local lowMax = Steering.computeMaxSteerRad(DEFAULT_STEER_TUNE, 0)
			local highMax = Steering.computeMaxSteerRad(DEFAULT_STEER_TUNE, 80)
			Harness.assertTrue(highMax < lowMax, "max steer decays with speed")
			Harness.assertNear(
				highMax,
				lowMax * DEFAULT_STEER_TUNE.minSteerRatio,
				1e-9,
				"minSteerRatio floor"
			)

			local cfg = Physics.DEFAULT_TIMESTEP
			local outputs: { number } = {}
			for idx, fps in { 20, 60, 240 } do
				local steer = 0
				local frames = Harness.buildFrameSequence(fps, 0.25)
				Harness.runFixedTimestep(
					cfg.stepSeconds,
					cfg.maxFrameDt,
					cfg.maxSubstepsPerFrame,
					frames,
					function(dt)
						steer = Steering.stepSteerInput(steer, 1, 15, DEFAULT_STEER_TUNE, dt)
					end
				)
				outputs[idx] = steer
			end
			Harness.assertNear(outputs[1], outputs[2], 1e-9, "steering 20 vs 60 FPS")
			Harness.assertNear(outputs[2], outputs[3], 1e-9, "steering 60 vs 240 FPS")
		end
	)

	Harness.test(
		"Powertrain: torque curve, D<->R, auto shifts, rev limiter, and 20/60/240 FPS",
		function()
			Harness.assertNear(
				Powertrain.evaluateTorqueNm(
					DEFAULT_POWERTRAIN_TUNE,
					DEFAULT_POWERTRAIN_TUNE.idleRpm
				),
				DEFAULT_POWERTRAIN_TUNE.idleTorqueNm,
				1e-6,
				"idle torque"
			)
			Harness.assertNear(
				Powertrain.evaluateTorqueNm(
					DEFAULT_POWERTRAIN_TUNE,
					DEFAULT_POWERTRAIN_TUNE.peakTorqueRpm
				),
				DEFAULT_POWERTRAIN_TUNE.peakTorqueNm,
				1e-6,
				"peak torque"
			)
			Harness.assertNear(
				Powertrain.evaluateTorqueNm(
					DEFAULT_POWERTRAIN_TUNE,
					DEFAULT_POWERTRAIN_TUNE.redlineRpm
				),
				DEFAULT_POWERTRAIN_TUNE.redlineTorqueNm,
				1e-6,
				"redline torque"
			)
			Harness.assertEqual(
				Powertrain.evaluateTorqueNm(
					DEFAULT_POWERTRAIN_TUNE,
					DEFAULT_POWERTRAIN_TUNE.redlineRpm + 200
				),
				0,
				"over-redline cuts torque"
			)

			local st = Powertrain.createState(DEFAULT_POWERTRAIN_TUNE)
			local out = Powertrain.step(st, DEFAULT_POWERTRAIN_TUNE, {
				rawThrottle = 0,
				rawBrake = 1,
				forwardSpeedMs = 0,
				driveWheelAvgRadSec = 0,
				autoMode = true,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, 1 / 60)
			Harness.assertEqual(out.gear, -1, "brake at rest switches to Reverse")
			Harness.assertTrue(
				out.wheelDriveTorqueNm < 0,
				"Reverse gear produces negative drive torque"
			)

			-- Switch back to 1st and trigger upshift at high RPM
			Powertrain.resetState(st, DEFAULT_POWERTRAIN_TUNE)
			st.rpm = DEFAULT_POWERTRAIN_TUNE.shiftUpRpm + 50
			st.throttleSmoothed = 1
			local shiftOut = Powertrain.step(st, DEFAULT_POWERTRAIN_TUNE, {
				rawThrottle = 1,
				rawBrake = 0,
				forwardSpeedMs = 12,
				driveWheelAvgRadSec = 35,
				autoMode = true,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, 1 / 60)
			Harness.assertEqual(shiftOut.shifting, true, "auto upshift triggers above shiftUpRpm")

			-- Rev limiter hysteresis
			st.shifting = false
			st.rpm = DEFAULT_POWERTRAIN_TUNE.redlineRpm
			local limOut = Powertrain.step(st, DEFAULT_POWERTRAIN_TUNE, {
				rawThrottle = 1,
				rawBrake = 0,
				forwardSpeedMs = 30,
				driveWheelAvgRadSec = 88,
				autoMode = false,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, 1 / 60)
			Harness.assertEqual(st.revLimiting, true, "rev limiter engages at redline")
			Harness.assertEqual(limOut.throttleOut, 0, "rev limiter cuts throttle")

			-- 20 / 60 / 240 FPS full longitudinal vehicle simulation invariance
			local p20, v20, pk20 = simulateVehicleAtFps(20)
			local p60, v60, pk60 = simulateVehicleAtFps(60)
			local p240, v240, pk240 = simulateVehicleAtFps(240)
			Harness.assertTrue(pk60 > 15, "vehicle accelerates above 15 m/s in 2s")
			Harness.assertTrue(v60 < pk60, "vehicle decelerates under braking")
			Harness.assertNear(p20, p60, 1e-6, "20 vs 60 FPS position")
			Harness.assertNear(p60, p240, 1e-6, "60 vs 240 FPS position")
			Harness.assertNear(v20, v60, 1e-6, "20 vs 60 FPS final speed")
			Harness.assertNear(v60, v240, 1e-6, "60 vs 240 FPS final speed")
			Harness.assertNear(pk20, pk60, 1e-6, "20 vs 60 FPS peak speed")
			Harness.assertNear(pk60, pk240, 1e-6, "60 vs 240 FPS peak speed")
		end
	)

	Harness.test(
		"HotPath Perf: 5,000 x (4-corner Tire + Powertrain.step) within p95 <= 0.05 ms",
		function()
			local st = Powertrain.createState(DEFAULT_POWERTRAIN_TUNE)
			local ptInput: Powertrain.PowertrainInput = {
				rawThrottle = 0.8,
				rawBrake = 0,
				forwardSpeedMs = 22.0,
				driveWheelAvgRadSec = 64.7,
				autoMode = true,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}
			local ptOut = Powertrain.step(st, DEFAULT_POWERTRAIN_TUNE, ptInput, 1 / 60)
			local tireInput: Tire.TireCornerInput = {
				grounded = true,
				normalForceN = 3530,
				cornerMassKg = 360,
				wheelRadiusMeters = 0.34,
				vLongMs = 22.0,
				vLatMs = 1.2,
				driveTorqueNm = 240,
				brakeTorqueNm = 0,
			}
			local tireOut: Tire.TireCornerOutput = {
				fxN = 0,
				fyN = 0,
				impulseLongNs = 0,
				impulseLatNs = 0,
				slipAngleRad = 0,
				gripUtilization = 0,
			}

			local sink = 0
			local bench = Harness.benchmarkHotPath("TirePowertrain4CornerStep", 5000, function()
				Powertrain.step(st, DEFAULT_POWERTRAIN_TUNE, ptInput, 1 / 60, ptOut)
				sink += ptOut.wheelDriveTorqueNm
				for _ = 1, 4 do
					Tire.solveCornerInto(DEFAULT_TIRE_TUNE, tireInput, 1 / 60, tireOut)
					sink += tireOut.impulseLongNs
				end
			end, 0.05, 128)
			Harness.assertFinite(sink, "tire/powertrain benchmark sink")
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
