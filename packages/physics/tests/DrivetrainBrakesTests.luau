--!strict

local BrakeThermals = require("../src/BrakeThermals")
local Differential = require("../src/Differential")
local SteeringAssist = require("../src/SteeringAssist")

local DrivetrainBrakesTests = {}
local GRAVITY = 9.80665

local function axIn(
	t: number,
	wL: number,
	wR: number,
	gL: boolean?,
	gR: boolean?
): Differential.AxleDiffInput
	return {
		inputTorqueNm = t,
		leftOmegaRadSec = wL,
		rightOmegaRadSec = wR,
		leftGrounded = gL,
		rightGrounded = gR,
	}
end

local function ctIn(
	t: number,
	wF: number,
	wR: number,
	sF: number?,
	sR: number?
): Differential.CenterDiffInput
	return {
		inputTorqueNm = t,
		frontAvgOmegaRadSec = wF,
		rearAvgOmegaRadSec = wR,
		frontSlipRatio = sF,
		rearSlipRatio = sR,
	}
end

local function rtIn(t: number, w: number, v: number, amb: number?): BrakeThermals.RotorStepInput
	return { commandedTorqueNm = t, wheelOmegaRadSec = w, vehicleSpeedMs = v, ambientTempC = amb }
end

local function ebIn(p: number, hb: number, dec: number): BrakeThermals.AxleBrakeInput
	return {
		brakePedal = p,
		handbrakeInput = hb,
		brakingDecelMs2 = dec,
		frontFadeScale = 1,
		rearFadeScale = 1,
	}
end

local function stIn(
	raw: number,
	vf: number,
	vr: number,
	yaw: number,
	slip: number,
	fy: number,
	fxL: number?,
	fxR: number?
): SteeringAssist.SteeringAssistInput
	return {
		rawSteerInput = raw,
		vForwardMs = vf,
		vRightMs = vr,
		yawRateRadSec = yaw,
		frontSlipAngleRad = slip,
		frontLateralForceN = fy,
		frontLeftFxN = fxL,
		frontRightFxN = fxR,
	}
end

local function register(Harness: any)
	local D, B, S = Differential, BrakeThermals, SteeringAssist
	local near, ok, eq, fin =
		Harness.assertNear, Harness.assertTrue, Harness.assertEqual, Harness.assertFinite

	Harness.test("Differential: torque conservation across Open/Torsen/ClutchLSD/Locked", function()
		local o, po, co = D.createAxleOutput(), D.createAxleOutput(), D.createAxleOutput()
		local dt, P = 1 / 60, D.PRESETS

		D.solveAxleInto(P.Open, axIn(800, 60, 20), dt, o)
		near(o.leftTorqueNm, 400, 1e-9, "Open L")
		near(o.rightTorqueNm, 400, 1e-9, "Open R")
		eq(o.lockingTorqueNm, 0, "Open zero lock")

		D.solveAxleInto(P.Torsen, axIn(400, 50, 30), dt, o)
		near(o.leftTorqueNm + o.rightTorqueNm, 400, 1e-9, "Torsen sum")
		near(o.leftTorqueNm, 100, 1e-6, "Torsen L 1/(1+TBR)")
		near(o.rightTorqueNm, 300, 1e-6, "Torsen R TBR/(1+TBR)")
		D.solveAxleInto(P.Torsen, axIn(400, 50, 30, false, true), dt, o)
		near(o.lockingTorqueNm, 0, 1e-9, "Torsen airborne wheel zero bias")

		local function evalLsd(tune: Differential.AxleDiffTune): (number, number)
			D.solveAxleInto(tune, axIn(600, 50, 25), dt, po)
			D.solveAxleInto(tune, axIn(-600, 50, 25), dt, co)
			near(po.leftTorqueNm + po.rightTorqueNm, 600, 1e-9, "LSD power sum")
			near(co.leftTorqueNm + co.rightTorqueNm, -600, 1e-9, "LSD coast sum")
			return math.abs(po.lockingTorqueNm), math.abs(co.lockingTorqueNm)
		end
		local p1, c1 = evalLsd(P.ClutchLSD1Way)
		local p15, c15 = evalLsd(P.ClutchLSD15Way)
		local p2, c2 = evalLsd(P.ClutchLSD2Way)
		ok(p1 > c1 and c1 < 120, "1-way locks on power, preload-only on coast")
		ok(p15 > c15 and c15 > c1, "1.5-way intermediate coast lock")
		near(p2, c2, 1e-6, "2-way symmetric power/coast lock")

		local wL, wR, iw = 48.0, 32.0, P.Locked.wheelInertiaKgm2
		D.solveAxleInto(P.Locked, axIn(500, wL, wR), dt, o)
		near(o.leftTorqueNm + o.rightTorqueNm, 500, 1e-9, "Locked sum")
		ok(math.abs(o.lockingTorqueNm) <= o.energyBudgetTorqueNm + 1e-9, "Locked energy cap")
		near(wL - (o.lockingTorqueNm / iw) * dt, wR + (o.lockingTorqueNm / iw) * dt, 1e-6, "sync")

		local rng = Harness.createRng(20261219)
		local all =
			{ P.Open, P.Torsen, P.ClutchLSD1Way, P.ClutchLSD15Way, P.ClutchLSD2Way, P.Locked }
		for i = 1, 120 do
			local tIn, oL, oR =
				rng:nextRange(-2500, 2500), rng:nextRange(-120, 120), rng:nextRange(-120, 120)
			local stepDt = rng:nextRange(1 / 240, 1 / 20)
			D.solveAxleInto(all[((i - 1) % #all) + 1], axIn(tIn, oL, oR), stepDt, o)
			near(o.leftTorqueNm + o.rightTorqueNm, tIn, 1e-6, "fuzz conservation")
			ok(-o.lockingTorqueNm * (oL - oR) <= 1e-9, "strictly dissipative")
		end
	end)

	Harness.test("Differential: AWD center static bias, active slip & viscous coupling", function()
		local o, dt, CP = D.createCenterOutput(), 1 / 60, D.CENTER_PRESETS
		D.solveCenterInto(CP.RWD, ctIn(1000, 30, 45), dt, o)
		near(o.frontTorqueNm, 0, 1e-9, "RWD F")
		near(o.rearTorqueNm, 1000, 1e-9, "RWD R")

		D.solveCenterInto(CP.FWD, ctIn(1000, 45, 30), dt, o)
		near(o.frontTorqueNm, 1000, 1e-9, "FWD F")
		near(o.rearTorqueNm, 0, 1e-9, "FWD R")

		D.solveCenterInto(CP.AWDSport, ctIn(1000, 40, 40, 0.05, 0.05), dt, o)
		near(o.frontTorqueNm, 400, 1e-6, "AWDSport 40% F")
		near(o.rearTorqueNm, 600, 1e-6, "AWDSport 60% R")

		D.solveCenterInto(CP.AWDOnDemand, ctIn(1000, 60, 35, 0.45, 0.05), dt, o)
		near(o.frontTorqueNm + o.rearTorqueNm, 1000, 1e-9, "AWD conservation")
		ok(o.dynamicFrontBias < 0.70 and o.rearTorqueNm > 400, "front slip shifts rearward")
		ok(math.abs(o.couplingTorqueNm) <= o.energyBudgetTorqueNm + 1e-9, "AWD energy cap")
	end)

	Harness.test("BrakeThermals: heating, fade, airflow cooling, EBD & handbrake", function()
		local street = B.PRESETS.Street
		local st, o = B.createRotorState(20), B.createRotorOutput()

		local coldF = B.computeFadeMultiplier(street, 20)
		local optF = B.computeFadeMultiplier(street, 250)
		local hotF = B.computeFadeMultiplier(street, 700)
		ok(coldF < optF and optF == 1.0, "cold bite < optimal 1.0")
		ok(hotF < 0.75 and hotF >= street.minFadeScale, "fade above 500 C")

		local heatIn = rtIn(2600, 95, 30, 20)
		for _ = 1, 600 do
			B.stepRotorInto(st, street, heatIn, 1 / 60, o)
		end
		ok(o.temperatureC > 600 and o.glowIntensity > 0, "hard braking >600 C + glow")
		ok(o.isFading and o.fadeScale < 0.85, "overheated rotor fades")

		local fSt, sSt = B.createRotorState(20), B.createRotorState(20)
		fSt.temperatureC, sSt.temperatureC = o.temperatureC, o.temperatureC
		local fOut, sOut = B.createRotorOutput(), B.createRotorOutput()
		local fIn, sIn = rtIn(0, 100, 35, 20), rtIn(0, 0, 0, 20)
		for _ = 1, 450 do
			B.stepRotorInto(fSt, street, fIn, 0.1, fOut)
			B.stepRotorInto(sSt, street, sIn, 0.1, sOut)
		end
		ok(fOut.temperatureC < sOut.temperatureC and fOut.temperatureC >= 20, "airflow cooling")
		ok(not fOut.isFading and fOut.fadeScale == 1.0, "cooled rotor recovers from fade")

		local ebd = B.EBD_SEDAN_PRESET
		local b0, b05, b10 =
			B.computeEbdFrontBias(ebd, 0),
			B.computeEbdFrontBias(ebd, 0.5 * GRAVITY),
			B.computeEbdFrontBias(ebd, 1.0 * GRAVITY)
		near(b05, 0.6574, 1e-3, "EBD 0.5g 65.7%")
		near(b10, 0.7593, 1e-3, "EBD 1.0g 75.9%")
		ok(b10 > b05 and b05 > b0, "EBD shifts forward under decel")

		local ao = B.createAxleOutput()
		B.solveAxleBrakesInto(ebd, ebIn(0, 1, 0), ao)
		eq(ao.frontWheelTorqueNm, 0, "handbrake zero front")
		ok(ao.rearWheelTorqueNm >= 1500 and not ao.rearAbsAllowed, "handbrake rear lock + no ABS")
	end)

	Harness.test("SteeringAssist: speed curve, oversteer counter-steer & Mz feedback", function()
		local pad = S.PRESETS.Gamepad
		local geom = table.clone(pad)
		geom.slipAllowanceGain = 0
		near(math.deg(S.computeSpeedMaxSteerRad(geom, 30 / 3.6)), 19.9, 0.15, "30 km/h geom")
		near(math.deg(S.computeSpeedMaxSteerRad(geom, 100 / 3.6)), 1.9, 0.15, "100 km/h geom")
		ok(S.computeSpeedMaxSteerRad(pad, 30) < S.computeSpeedMaxSteerRad(pad, 8), "speed decay")

		local stR, stL, oR, oL =
			S.createState(), S.createState(), S.createOutput(), S.createOutput()
		S.stepInto(stR, pad, stIn(0, 22, -6.0, 0.85, math.rad(4), 3900), 1 / 60, oR)
		S.stepInto(stL, pad, stIn(0, 22, 6.0, -0.85, -math.rad(4), -3900), 1 / 60, oL)
		ok(oR.counterSteerRad < -0.15, "right oversteer counter-steers left")
		ok(oL.counterSteerRad > 0.15, "left oversteer counter-steers right")
		near(oR.counterSteerRad, -oL.counterSteerRad, 1e-9, "counter-steer symmetry")

		local stU, oU = S.createState(), S.createOutput()
		S.stepInto(stU, pad, stIn(0.8, 22, 0, 0.10, math.rad(10), 4800, -4000, -1000), 1 / 60, oU)
		near(oU.counterSteerRad, 0, 1e-9, "understeer zero wrong-way counter-steer")
		ok(oU.gripWarning > 0.5, "grip warning triggers near peak slip")

		local tp1 = S.computePneumaticTrailM(pad, math.rad(1)) * 1000
		local tp4 = S.computePneumaticTrailM(pad, math.rad(4)) * 1000
		local tp8 = S.computePneumaticTrailM(pad, math.rad(8)) * 1000
		local tp14 = S.computePneumaticTrailM(pad, math.rad(14)) * 1000
		near(tp1, 37.0, 0.5, "trail 1 deg")
		near(tp4, 25.5, 0.5, "trail 4 deg")
		ok(tp8 < tp4 and tp14 < 0, "trail drops before limit and inverts at 14 deg")
		ok(oR.aligningTorqueNm < -90, "Mz peaks ~-99 N*m at 4 deg")
		near(S.computeStaticBoreTorqueNm(1.0, 4088, 0.075), 204.4, 0.5, "bore torque ~204 N*m")
	end)

	Harness.test("20 / 60 / 120 / 240 Hz invariance across all 3 modules", function()
		local rates = { 20, 60, 120, 240 }
		local sRes, bRes, dRes = {}, {}, {}
		local sInp = stIn(0.75, 20, 0, 0.1, math.rad(3), 2500)
		local bInp, lsd = rtIn(1600, 70, 25, 20), D.PRESETS.ClutchLSD15Way

		for idx, fps in rates do
			local dt, steps = 1 / fps, math.floor(fps + 0.5)
			local sSt, sO = S.createState(), S.createOutput()
			local bSt, bO = B.createRotorState(100), B.createRotorOutput()
			local dO, oL, oR = D.createAxleOutput(), 50.0, 35.0
			for _ = 1, steps do
				S.stepInto(sSt, S.PRESETS.Gamepad, sInp, dt, sO)
				B.stepRotorInto(bSt, B.PRESETS.Street, bInp, dt, bO)
				D.solveAxleInto(lsd, axIn(500, oL, oR), dt, dO)
				oL += (dO.leftTorqueNm - 250) / lsd.wheelInertiaKgm2 * dt
				oR += (dO.rightTorqueNm - 250) / lsd.wheelInertiaKgm2 * dt
			end
			sRes[idx], bRes[idx], dRes[idx] = sO.steerAngleRad, bO.temperatureC, oL - oR
		end

		for i = 2, #rates do
			near(sRes[1], sRes[i], 1e-9, "SteeringAssist FPS invariant")
			near(bRes[1], bRes[i], 0.25, "BrakeThermals FPS invariant")
			near(dRes[1], dRes[i], 1e-4, "Differential FPS invariant")
		end
	end)

	Harness.test("NaN / Inf / zero-dt safety and hot-path perf benchmark", function()
		local nan = 0 / 0
		local dA, dC = D.createAxleOutput(), D.createCenterOutput()
		D.solveAxleInto(D.PRESETS.ClutchLSD2Way, axIn(nan, math.huge, -math.huge), 0, dA)
		local badC = ctIn(math.huge, nan, -math.huge, nan, math.huge)
		D.solveCenterInto(D.CENTER_PRESETS.AWDSport, badC, -0.05, dC)
		fin(dA.leftTorqueNm + dA.rightTorqueNm + dC.frontTorqueNm + dC.rearTorqueNm, "NaN diff")

		local bSt, bO = B.createRotorState(nan), B.createRotorOutput()
		bSt.temperatureC = nan
		B.stepRotorInto(bSt, B.PRESETS.Street, rtIn(math.huge, nan, -math.huge, nan), 0, bO)
		fin(bO.temperatureC + bO.fadeScale + bO.glowIntensity, "NaN brake")

		local sSt, sO = S.createState(), S.createOutput()
		sSt.steerAngleRad = nan
		local badS = stIn(nan, math.huge, -math.huge, nan, nan, math.huge, nan, -math.huge)
		S.stepInto(sSt, S.PRESETS.Gamepad, badS, 0, sO)
		fin(sO.steerAngleRad + sO.kingpinTorqueNm + sO.gripWarning, "NaN steer")

		local aI, cI = axIn(750, 52, 44), ctIn(1200, 48, 52, 0.04, 0.12)
		local rI, stI, eI =
			rtIn(1400, 65, 24), stIn(0.4, 24, -1.5, 0.35, 0.06, 3200), ebIn(0.7, 0, 7.5)
		local eO, sink = B.createAxleOutput(), 0
		local bench = Harness.benchmarkHotPath("DrivetrainBrakesSteerStep", 5000, function()
			D.solveCenterInto(D.CENTER_PRESETS.AWDSport, cI, 1 / 60, dC)
			D.solveAxleInto(D.PRESETS.ClutchLSD15Way, aI, 1 / 60, dA)
			B.stepRotorInto(bSt, B.PRESETS.Street, rI, 1 / 60, bO)
			B.solveAxleBrakesInto(B.EBD_SEDAN_PRESET, eI, eO)
			S.stepInto(sSt, S.PRESETS.Gamepad, stI, 1 / 60, sO)
			sink += dA.leftTorqueNm + bO.temperatureC + eO.frontWheelTorqueNm + sO.steerAngleRad
		end, 0.05, 128)
		fin(sink, "benchmark sink")
		local fmt = "[BENCH] %s: p95=%.5f ms gc=%.2f KB"
		print(string.format(fmt, bench.label, bench.p95Ms, bench.gcDeltaKb))
	end)
end

DrivetrainBrakesTests.register = register
return table.freeze(DrivetrainBrakesTests)
