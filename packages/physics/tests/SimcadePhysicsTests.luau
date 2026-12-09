--!strict

local Assists = require("../src/Assists")
local FixedTimestep = require("../src/FixedTimestep")
local ForcedInduction = require("../src/ForcedInduction")
local PacejkaTire = require("../src/PacejkaTire")
local Physics = require("../src")
local Powertrain = require("../src/Powertrain")
local SurfaceMap = require("../src/SurfaceMap")
local Suspension = require("../src/Suspension")
local Units = require("../src/Units")

local DEFAULT_PACEJKA: PacejkaTire.PacejkaTireTune = {
	pacejkaB = 11.0,
	pacejkaC = 1.65,
	pacejkaD = 1.18,
	pacejkaE = 0.55,
	baseGripScale = 1.0,
	optimalSlipRatio = 0.12,
	optimalSlipAngleRad = 0.14,
	referenceLoadN = 3530,
	loadSensitivity = 0.18,
	minLoadGripScale = 0.68,
	maxLoadGripScale = 1.18,
	camberThrustCoeff = 0.30,
	camberGripLoss = 1.2,
	wheelInertiaKgm2 = 1.4,
	spinDampingNms = 0.25,
	rollingResistanceCoeff = 0.015,
	lowSpeedThresholdMs = 2.0,
	lowSpeedLatDampingRate = 14.0,
	restLongDampingRate = 10.0,
}

local DEFAULT_TURBO: ForcedInduction.ForcedInductionTune = {
	inductionType = "Turbo",
	maxBoostBar = 1.1,
	spoolStartRpm = 2200,
	peakBoostRpm = 5200,
	spoolUpRate = 5.0,
	spoolDownRate = 8.0,
	torqueGainPerBar = 0.45,
	superchargerParasiticLoss = 0.05,
}

local DEFAULT_POWERTRAIN: Powertrain.BasicPowertrainTune = {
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
	dctShiftDurationSec = 0.05,
	dctTorqueRetention = 0.38,
	driveBias = 0.55,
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
	forcedInduction = DEFAULT_TURBO,
}

local DEFAULT_ASSISTS: Assists.AssistsTune = {
	absEnabled = true,
	absSlipThreshold = 0.18,
	absMinBrakeScale = 0.20,
	tcsEnabled = true,
	tcsSlipThreshold = 0.20,
	tcsMinTorqueScale = 0.45,
	escEnabled = true,
	escMinSpeedMs = 8.0,
	escUndersteerGradient = 0.0025,
	escYawRateThresholdRadSec = 0.15,
	escMaxBrakeTorqueNm = 2800,
	escThrottleCut = 0.55,
	launchControlEnabled = true,
	launchRpm = 4200,
	launchMaxSpeedMs = 12.0,
	launchTargetSlip = 0.18,
}

local function makeInput(
	grounded: boolean,
	fz: number,
	vLong: number,
	vLat: number,
	omega: number,
	camber: number,
	drive: number,
	brake: number
): PacejkaTire.PacejkaCornerInput
	return {
		grounded = grounded,
		normalForceN = fz,
		cornerMassKg = 360,
		wheelRadiusMeters = 0.34,
		vLongMs = vLong,
		vLatMs = vLat,
		wheelOmegaRadSec = omega,
		camberRad = camber,
		surfaceGripScale = 1.0,
		surfaceStiffnessScale = 1.0,
		surfaceRollingScale = 1.0,
		driveTorqueNm = drive,
		brakeTorqueNm = brake,
	}
end

local function simulateSimcadeAtFps(fps: number): (number, number, number, number)
	local cfg = Physics.DEFAULT_TIMESTEP
	local acc = FixedTimestep.create()
	local ptState = Powertrain.createState(DEFAULT_POWERTRAIN)
	local ptOut = Powertrain.step(ptState, DEFAULT_POWERTRAIN, {
		rawThrottle = 0,
		rawBrake = 0,
		forwardSpeedMs = 0,
		driveWheelAvgRadSec = 0,
		autoMode = true,
		transMode = "DCT",
		pBrake = false,
		clutchHeld = false,
		shiftUpQueued = false,
		shiftDownQueued = false,
		isOn = true,
	}, 0)
	local assistsOut = Assists.createOutput(4)
	local tireOut: PacejkaTire.PacejkaCornerOutput = {
		fxN = 0,
		fyN = 0,
		impulseLongNs = 0,
		impulseLatNs = 0,
		wheelOmegaNextRadSec = 0,
		slipRatio = 0,
		slipAngleRad = 0,
		effectiveMu = 0,
		gripUtilization = 0,
	}
	local surfOut = SurfaceMap.resolve("Asphalt", 0, "Sport")
	local omegas = { 0, 0, 0, 0 }
	local slips = { 0, 0, 0, 0 }
	local grounded = { true, true, true, true }
	local isFront = { true, true, false, false }
	local isLeft = { true, false, true, false }
	local driven = { true, true, true, true }

	local massKg = 1440
	local cornerMassKg = 360
	local normalN = cornerMassKg * Units.GRAVITY_EARTH_MS2
	local radiusM = 0.34
	local vMs = 0
	local posM = 0
	local peakSpeedMs = 0

	local frameDt = 1 / fps
	local totalFrames = math.floor(4.0 * fps + 0.5)
	for frame = 1, totalFrames do
		local tSec = frame * frameDt
		local rawT = if tSec <= 3.0 then 1 else 0
		local rawB = if tSec > 3.0 then 1 else 0
		FixedTimestep.advance(acc, cfg, frameDt, function(dt: number)
			local avgOmega = (omegas[1] + omegas[2] + omegas[3] + omegas[4]) * 0.25
			Assists.evaluateInto(DEFAULT_ASSISTS, {
				speedMs = math.abs(vMs),
				forwardSpeedMs = vMs,
				yawRateRadSec = 0,
				steerAngleRad = 0,
				wheelbaseMeters = 2.7,
				throttleInput = rawT,
				brakeInput = rawB,
				gear = ptState.gear,
				cornerCount = 4,
				cornerGrounded = grounded,
				cornerIsFront = isFront,
				cornerIsLeft = isLeft,
				cornerDriven = driven,
				cornerSlipRatio = slips,
			}, assistsOut)

			Powertrain.step(ptState, DEFAULT_POWERTRAIN, {
				rawThrottle = rawT,
				rawBrake = rawB,
				forwardSpeedMs = vMs,
				driveWheelAvgRadSec = math.abs(avgOmega),
				autoMode = true,
				transMode = "DCT",
				torqueMultiplier = assistsOut.throttleScale,
				launchControlActive = assistsOut.launchActive,
				launchRpm = DEFAULT_ASSISTS.launchRpm,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, dt, ptOut)

			local cornerDrive = ptOut.wheelDriveTorqueNm / 4
			local totalFxN = 0
			for i = 1, 4 do
				local cornerBrake = (ptOut.serviceBrakeTorqueNm / 4)
						* assistsOut.cornerBrakeScale[i]
					+ ptOut.engineBrakeTorqueNm / 4
				PacejkaTire.solveCornerInto(DEFAULT_PACEJKA, {
					grounded = true,
					normalForceN = normalN,
					cornerMassKg = cornerMassKg,
					wheelRadiusMeters = radiusM,
					vLongMs = vMs,
					vLatMs = 0,
					wheelOmegaRadSec = omegas[i],
					camberRad = 0,
					surfaceGripScale = surfOut.gripScale,
					surfaceStiffnessScale = surfOut.stiffnessScale,
					surfaceRollingScale = surfOut.rollingScale,
					driveTorqueNm = cornerDrive,
					brakeTorqueNm = cornerBrake,
				}, dt, tireOut)
				omegas[i] = tireOut.wheelOmegaNextRadSec
				slips[i] = tireOut.slipRatio
				totalFxN += tireOut.fxN
			end

			vMs += ((totalFxN + ptOut.aeroDragN) / massKg) * dt
			posM += vMs * dt
			if vMs > peakSpeedMs then
				peakSpeedMs = vMs
			end
		end)
	end

	return posM, vMs, peakSpeedMs, omegas[1]
end

local function register(Harness: any)
	Harness.test("PacejkaTire: Magic Formula, combined slip, load sensitivity, camber", function()
		local low = PacejkaTire.evaluateMagicFormula(0.05, 11, 1.65, 1.18, 0.55)
		local peak = PacejkaTire.evaluateMagicFormula(0.12, 11, 1.65, 1.18, 0.55)
		local over = PacejkaTire.evaluateMagicFormula(0.65, 11, 1.65, 1.18, 0.55)
		Harness.assertTrue(peak > low and peak > over, "Magic Formula peaks around optimal slip")

		local pureLat = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 3530, 20.0, 2.8, 20.0 / 0.34, 0, 0, 0),
			1 / 60
		)
		local combined = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 3530, 20.0, 2.8, 28.0 / 0.34, 0, 1200, 0),
			1 / 60
		)
		Harness.assertTrue(
			math.abs(combined.fyN) < math.abs(pureLat.fyN),
			"Combined slip reduces lateral force under heavy longitudinal slip"
		)

		local lightLoad = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 2000, 18.0, 0, 18.0 / 0.34, 0, 0, 0),
			1 / 60
		)
		local heavyLoad = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 6000, 18.0, 0, 18.0 / 0.34, 0, 0, 0),
			1 / 60
		)
		Harness.assertTrue(
			heavyLoad.effectiveMu < lightLoad.effectiveMu,
			"Load sensitivity reduces effective mu at higher Fz"
		)

		local camL = Suspension.computeDynamicCamberRad(-1.5, -12, 0.16, 0.11, true)
		local camR = Suspension.computeDynamicCamberRad(-1.5, -12, 0.16, 0.11, false)
		Harness.assertNear(camL, -camR, 1e-9, "Dynamic camber is left/right symmetric")
	end)

	Harness.test("ARB & SurfaceMap: roll load transfer and material/compound ordering", function()
		Harness.assertEqual(
			Suspension.computeArbForceN(0.12, 0.12, 18000),
			0,
			"equal comp zero ARB"
		)
		local arbRoll = Suspension.computeArbForceN(0.18, 0.08, 18000)
		Harness.assertNear(arbRoll, 1800, 1e-9, "ARB force scales linearly with diff")

		local dryAsphalt = SurfaceMap.resolve("Asphalt", 0, "Sport")
		local wetAsphalt = SurfaceMap.resolve("Asphalt", 1, "Sport")
		local grass = SurfaceMap.resolve("Grass", 0.2, "Sport")
		local ice = SurfaceMap.resolve("Ice", 0.5, "Sport")
		Harness.assertTrue(
			dryAsphalt.gripScale > wetAsphalt.gripScale
				and wetAsphalt.gripScale > grass.gripScale
				and grass.gripScale > ice.gripScale,
			"AsphaltDry > AsphaltWet > Grass > Ice"
		)

		local slickMud = SurfaceMap.resolve("Mud", 0.8, "Slick")
		local offRoadMud = SurfaceMap.resolve("Mud", 0.8, "OffRoad")
		Harness.assertTrue(offRoadMud.gripScale > slickMud.gripScale, "OffRoad beats Slick on Mud")
	end)

	Harness.test("Wheel omega: rest decay, 15 deg hill-hold, 20 FPS brake, wheelspin", function()
		local dt = 1 / 60
		local vRest = 0.08
		local omegaRest = vRest / 0.34
		for _ = 1, 60 do
			local out = PacejkaTire.solveCorner(
				DEFAULT_PACEJKA,
				makeInput(true, 3530, vRest, 0.02, omegaRest, 0, 0, 0),
				dt
			)
			vRest += out.impulseLongNs / 360
			omegaRest = out.wheelOmegaNextRadSec
		end
		Harness.assertTrue(math.abs(vRest) < 1e-3, "rest micro-damping holds 0 km/h")

		local slopeRad = math.rad(15)
		local normalN = 360 * Units.GRAVITY_EARTH_MS2 * math.cos(slopeRad)
		local gSlope = 360 * Units.GRAVITY_EARTH_MS2 * math.sin(slopeRad)
		local vSlope = 0
		local omegaSlope = 0
		for _ = 1, 120 do
			vSlope += (gSlope / 360) * dt
			local out = PacejkaTire.solveCorner(
				DEFAULT_PACEJKA,
				makeInput(true, normalN, vSlope, 0, omegaSlope, 0, 0, 1750),
				dt
			)
			vSlope += out.impulseLongNs / 360
			omegaSlope = out.wheelOmegaNextRadSec
		end
		Harness.assertTrue(math.abs(vSlope) < 0.05, "15 deg slope hill-hold stable")

		local hardBrake = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 3530, 0.35, 0, 1.0, 0, 0, 5000),
			1 / 20
		)
		Harness.assertTrue(
			hardBrake.wheelOmegaNextRadSec >= 0,
			"20 FPS hard brake never flips wheel omega sign"
		)

		local spinOut = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 2000, 5.0, 0, 5.0 / 0.34, 0, 3500, 0),
			dt
		)
		Harness.assertTrue(
			spinOut.wheelOmegaNextRadSec > 5.0 / 0.34 and spinOut.slipRatio > 0,
			"Excess drive torque spins wheel omega forward"
		)

		local vDrop = 7.0
		local omegaBefore = 10.0 / 0.34
		local coastSpike = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 12000, vDrop, 0, omegaBefore, 0, 0, 0),
			dt
		)
		local maxRotTransfer = (
			DEFAULT_PACEJKA.wheelInertiaKgm2 * math.abs(omegaBefore - vDrop / 0.34)
		) / 0.34
		Harness.assertTrue(
			math.abs(coastSpike.fxN * dt) <= maxRotTransfer + 1e-4,
			"Coasting tire force spike cannot exceed wheel rotational momentum"
		)

		local engineBrakeSpike = PacejkaTire.solveCorner(
			DEFAULT_PACEJKA,
			makeInput(true, 12000, vDrop, 0, omegaBefore, 0, 0, 50),
			dt
		)
		Harness.assertTrue(
			math.abs(engineBrakeSpike.fxN * dt) <= maxRotTransfer + 1e-4
				and engineBrakeSpike.fxN < 2500,
			"Engine-braking tire force spike with overspeed wheel stays bounded by rotational momentum"
		)

		local susTune: Suspension.SuspensionCornerTune = {
			naturalFrequencyHz = 2.0,
			dampingRatioBump = 0.45,
			dampingRatioRebound = 0.65,
			restLengthMeters = 0.42,
			bumpStopRatio = 0.82,
			bumpStopStiffnessRatio = 2.5,
		}
		local susCal = Suspension.calibrateCorner(360, susTune)
		local bottomOut = Suspension.solveCorner(susCal, susTune, {
			grounded = true,
			hitDistanceMeters = 0,
			compressionVelocityMs = 8.0,
			surfaceNormalDotUp = 1,
		}, dt)
		Harness.assertTrue(
			bottomOut.normalForceN <= 8.05 * susCal.cornerMassKg * susCal.gravityMs2,
			"Suspension hard bottom-out normal force is G-capped"
		)

		local omegaStopped = 20.0
		for _ = 1, 15 do
			local out = PacejkaTire.solveCorner(
				DEFAULT_PACEJKA,
				makeInput(true, 3530, 0, 0, omegaStopped, 0, 0, 0),
				dt
			)
			omegaStopped = out.wheelOmegaNextRadSec
		end
		Harness.assertTrue(
			math.abs(omegaStopped) < 0.05,
			"Residual wheel omega decays cleanly to zero at rest"
		)

		local vSlow = 1.0
		local omegaSlow = 0
		for _ = 1, 15 do
			local out = PacejkaTire.solveCorner(
				DEFAULT_PACEJKA,
				makeInput(true, 3530, vSlow, 0, omegaSlow, 0, 0, 0),
				dt
			)
			omegaSlow = out.wheelOmegaNextRadSec
		end
		local expectedSlow = vSlow / 0.34
		Harness.assertTrue(
			math.abs(omegaSlow - expectedSlow) <= expectedSlow * 0.05,
			"Slow rolling wheel omega syncs with ground speed"
		)
	end)

	Harness.test(
		"ForcedInduction, DCT & Assists: Turbo, Supercharger, ABS/TCS/ESC/Launch",
		function()
			local fiState = ForcedInduction.createState()
			local turboMult = 1
			for _ = 1, 30 do
				turboMult =
					ForcedInduction.step(fiState, DEFAULT_TURBO, 4800, 1.0, true, 1 / 60, 7500)
			end
			Harness.assertTrue(
				turboMult > 1.2 and fiState.boostBar > 0.5,
				"Turbo spools up and boosts torque"
			)

			local scState = ForcedInduction.createState()
			local scMult = ForcedInduction.step(scState, {
				inductionType = "Supercharger",
				maxBoostBar = 0.8,
				spoolStartRpm = 1000,
				peakBoostRpm = 7000,
				spoolUpRate = 10,
				spoolDownRate = 10,
				torqueGainPerBar = 0.45,
				superchargerParasiticLoss = 0.05,
			}, 6000, 1.0, true, 1 / 60, 7500)
			Harness.assertTrue(scMult > 1.05, "Supercharger provides immediate boost")

			local pt = Powertrain.createState(DEFAULT_POWERTRAIN)
			pt.rpm = DEFAULT_POWERTRAIN.shiftUpRpm + 100
			pt.throttleSmoothed = 1
			local dctOut = Powertrain.step(pt, DEFAULT_POWERTRAIN, {
				rawThrottle = 1,
				rawBrake = 0,
				forwardSpeedMs = 14,
				driveWheelAvgRadSec = 41,
				autoMode = true,
				transMode = "DCT",
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}, 1 / 60)
			Harness.assertTrue(
				dctOut.shifting and dctOut.wheelDriveTorqueNm > 0,
				"DCT retains partial drive torque during fast shift"
			)

			local aOut = Assists.createOutput(4)
			Assists.evaluateInto(DEFAULT_ASSISTS, {
				speedMs = 24,
				forwardSpeedMs = 24,
				yawRateRadSec = 0.65,
				steerAngleRad = math.rad(3),
				wheelbaseMeters = 2.7,
				throttleInput = 0.8,
				brakeInput = 0.9,
				gear = 2,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { -0.40, 0.32, 0.05, 0.05 },
			}, aOut)
			Harness.assertTrue(aOut.absActive and aOut.cornerBrakeScale[1] < 1, "ABS modulates FL")
			Harness.assertTrue(aOut.tcsActive and aOut.throttleScale < 1, "TCS cuts throttle")
			Harness.assertTrue(
				aOut.escActive and aOut.cornerEscBrakeNm[1] > 0 and aOut.cornerEscBrakeNm[2] == 0,
				"ESC brakes outer-front FL on right oversteer"
			)

			Assists.evaluateInto(DEFAULT_ASSISTS, {
				speedMs = 0.5,
				forwardSpeedMs = 0.5,
				yawRateRadSec = 0,
				steerAngleRad = 0,
				wheelbaseMeters = 2.7,
				throttleInput = 1.0,
				brakeInput = 0,
				gear = 1,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { 0.02, 0.02, 0.02, 0.02 },
			}, aOut)
			Harness.assertTrue(aOut.launchActive, "Launch Control activates in 1st gear at rest")

			Assists.evaluateInto(DEFAULT_ASSISTS, {
				speedMs = 20,
				forwardSpeedMs = 20,
				yawRateRadSec = 0.15,
				steerAngleRad = math.rad(12),
				wheelbaseMeters = 2.7,
				throttleInput = 0.5,
				brakeInput = 0,
				gear = 2,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { 0, 0, 0, 0 },
			}, aOut)
			Harness.assertTrue(
				aOut.escActive
					and aOut.cornerEscBrakeNm[4] > 0
					and aOut.cornerEscBrakeNm[1] == 0
					and aOut.cornerEscBrakeNm[2] == 0,
				"ESC brakes inside rear wheel on right understeer without stealing front grip"
			)

			Assists.evaluateInto(DEFAULT_ASSISTS, {
				speedMs = 20,
				forwardSpeedMs = 20,
				yawRateRadSec = 0.15,
				steerAngleRad = math.rad(12),
				wheelbaseMeters = 2.7,
				throttleInput = 0,
				brakeInput = 0.8,
				gear = 2,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { 0, 0, 0, 0 },
			}, aOut)
			Harness.assertTrue(
				aOut.cornerEscBrakeNm[1] == 0 and aOut.cornerEscBrakeNm[2] == 0,
				"ESC skips extra front braking under heavy driver braking during understeer"
			)
		end
	)

	Harness.test("Simcade 20 / 60 / 240 FPS full 4-corner vehicle invariance", function()
		local p20, v20, pk20, w20 = simulateSimcadeAtFps(20)
		local p60, v60, pk60, w60 = simulateSimcadeAtFps(60)
		local p240, v240, pk240, w240 = simulateSimcadeAtFps(240)
		Harness.assertTrue(
			pk60 > 18,
			string.format("Simcade car accelerates strongly in 3s (got %.3f m/s)", pk60)
		)
		Harness.assertTrue(v60 < pk60, "Simcade car decelerates under braking")
		Harness.assertNear(p20, p60, 1e-5, "Simcade 20 vs 60 FPS pos")
		Harness.assertNear(p60, p240, 1e-5, "Simcade 60 vs 240 FPS pos")
		Harness.assertNear(v20, v60, 1e-5, "Simcade 20 vs 60 FPS speed")
		Harness.assertNear(v60, v240, 1e-5, "Simcade 60 vs 240 FPS speed")
		Harness.assertNear(pk20, pk60, 1e-5, "Simcade 20 vs 60 FPS peak")
		Harness.assertNear(pk60, pk240, 1e-5, "Simcade 60 vs 240 FPS peak")
		Harness.assertNear(w20, w60, 1e-5, "Simcade 20 vs 60 FPS omega")
		Harness.assertNear(w60, w240, 1e-5, "Simcade 60 vs 240 FPS omega")
	end)

	Harness.test(
		"HotPath Perf: 5,000 x full Phase 4 4-corner step within p95 <= 0.05 ms",
		function()
			local st = Powertrain.createState(DEFAULT_POWERTRAIN)
			local ptInput: Powertrain.PowertrainInput = {
				rawThrottle = 0.85,
				rawBrake = 0,
				forwardSpeedMs = 25.0,
				driveWheelAvgRadSec = 73.5,
				autoMode = true,
				transMode = "DCT",
				torqueMultiplier = 1,
				pBrake = false,
				clutchHeld = false,
				shiftUpQueued = false,
				shiftDownQueued = false,
				isOn = true,
			}
			local ptOut = Powertrain.step(st, DEFAULT_POWERTRAIN, ptInput, 1 / 60)
			local aOut = Assists.createOutput(4)
			local aIn: Assists.AssistsInput = {
				speedMs = 25.0,
				forwardSpeedMs = 25.0,
				yawRateRadSec = 0.1,
				steerAngleRad = 0.05,
				wheelbaseMeters = 2.7,
				throttleInput = 0.85,
				brakeInput = 0,
				gear = 2,
				cornerCount = 4,
				cornerGrounded = { true, true, true, true },
				cornerIsFront = { true, true, false, false },
				cornerIsLeft = { true, false, true, false },
				cornerDriven = { true, true, true, true },
				cornerSlipRatio = { 0.04, 0.04, 0.06, 0.06 },
			}
			local surfOut = SurfaceMap.resolve("Asphalt", 0, "Sport")
			local pIn = makeInput(true, 3530, 25.0, 1.0, 74.0, -0.02, 220, 0)
			local pOut: PacejkaTire.PacejkaCornerOutput = {
				fxN = 0,
				fyN = 0,
				impulseLongNs = 0,
				impulseLatNs = 0,
				wheelOmegaNextRadSec = 0,
				slipRatio = 0,
				slipAngleRad = 0,
				effectiveMu = 0,
				gripUtilization = 0,
			}
			local cal = Suspension.calibrateCorner(360, {
				naturalFrequencyHz = 2.0,
				dampingRatioBump = 0.45,
				dampingRatioRebound = 0.65,
				restLengthMeters = 0.42,
				bumpStopRatio = 0.82,
				bumpStopStiffnessRatio = 6.0,
			})
			local susTune: Suspension.SuspensionCornerTune = {
				naturalFrequencyHz = 2.0,
				dampingRatioBump = 0.45,
				dampingRatioRebound = 0.65,
				restLengthMeters = 0.42,
				bumpStopRatio = 0.82,
				bumpStopStiffnessRatio = 6.0,
			}
			local susIn: Suspension.CornerInput = {
				grounded = true,
				hitDistanceMeters = 0.36,
				compressionVelocityMs = 0.1,
				surfaceNormalDotUp = 1,
			}
			local susOut = Suspension.solveCorner(cal, susTune, susIn, 1 / 60)

			local sink = 0
			local bench = Harness.benchmarkHotPath("Simcade4CornerStep", 5000, function()
				Assists.evaluateInto(DEFAULT_ASSISTS, aIn, aOut)
				Powertrain.step(st, DEFAULT_POWERTRAIN, ptInput, 1 / 60, ptOut)
				SurfaceMap.resolveInto("Asphalt", 0, "Sport", surfOut)
				sink += Suspension.computeArbForceN(0.06, 0.04, 18000)
				for _ = 1, 4 do
					Suspension.solveCornerInto(cal, susTune, susIn, 1 / 60, susOut)
					PacejkaTire.solveCornerInto(DEFAULT_PACEJKA, pIn, 1 / 60, pOut)
					sink += pOut.impulseLongNs
				end
			end, 0.05, 128)
			Harness.assertFinite(sink, "simcade benchmark sink")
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
