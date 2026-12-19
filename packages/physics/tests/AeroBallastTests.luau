--!strict

local Aerodynamics = require("../src/Aerodynamics")
local InertiaBallast = require("../src/InertiaBallast")
local Units = require("../src/Units")

local AeroBallastTests = {}

local function makeAeroInput(vFwd: number, vRight: number?): Aerodynamics.AeroInput
	return {
		vForwardMs = vFwd,
		vRightMs = vRight or 0,
		windForwardMs = 0,
		windRightMs = 0,
		frontRideHeightM = 0.15,
		rearRideHeightM = 0.15,
		slipstreamDragReduction = 0,
	}
end

local function makeBlock(): InertiaBallast.BallastBlock
	return { massKg = 0, size = vector.zero, offset = vector.zero, densityKgM3 = 0 }
end

local function makeCal(): InertiaBallast.MassCalibration
	return {} :: any
end

local function makeLt(): InertiaBallast.LoadTransferOutput
	return {} :: any
end

function AeroBallastTests.register(Harness: any)
	Harness.test("Aerodynamics: Sedan reference drag at 27.78 m/s (-312 N) & top speed", function()
		local sedan = Aerodynamics.PRESETS.Sedan
		Harness.assertNear(sedan.cdA, 0.66, 1e-9, "Sedan CdA preset")
		Harness.assertNear(Aerodynamics.AIR_DENSITY_ISA, 1.225, 1e-9, "ISA air density")

		local out = Aerodynamics.createOutput()
		Aerodynamics.solveInto(sedan, makeAeroInput(27.78), out)
		Harness.assertNear(out.fxN, -312, 3.12, "Sedan drag at 27.78 m/s within 1% of -312 N")
		Harness.assertNear(out.fxN, -311.9712, 0.05, "Sedan drag exact quadratic")
		Harness.assertTrue(out.frontLiftN > 0 and out.rearLiftN > 0, "Sedan mild lift")

		Aerodynamics.solveInto(sedan, makeAeroInput(55.56), out)
		Harness.assertNear(out.fxN, -1248, 12.48, "200 km/h quadratic 4x drag")

		Aerodynamics.solveInto(sedan, makeAeroInput(-15), out)
		Harness.assertTrue(out.fxN > 0 and out.frontLiftN == 0, "reverse drag & zero wing lift")

		local v150 = Aerodynamics.computeTopSpeedMs(150000, sedan.cdA, 1500, 0.010)
		local v300 = Aerodynamics.computeTopSpeedMs(300000, sedan.cdA, 1500, 0.010)
		Harness.assertNear(Units.msToKmh(v150), 253, 2.0, "150 kW top speed ~253 km/h")
		Harness.assertNear(Units.msToKmh(v300), 321, 2.0, "300 kW top speed ~321 km/h")
	end)

	Harness.test("Aerodynamics: downforce split, ground-effect gain & stall clamp", function()
		local gt, sports = Aerodynamics.PRESETS.GTTrack, Aerodynamics.PRESETS.Sports
		local out = Aerodynamics.createOutput()
		local inp = makeAeroInput(69.44)
		inp.frontRideHeightM, inp.rearRideHeightM = gt.refRideHeightM, gt.refRideHeightM
		Aerodynamics.solveInto(gt, inp, out)
		Harness.assertTrue(out.frontLiftN < 0 and out.rearLiftN < 0, "GTTrack downforce")
		Harness.assertTrue(out.totalDownforceN > 8000, "GTTrack downforce at 250 km/h")
		Harness.assertTrue(
			out.aeroBalanceFront > 0.35 and out.aeroBalanceFront < 0.45,
			"GT balance"
		)

		Aerodynamics.solveInto(sports, makeAeroInput(55.56), out)
		Harness.assertTrue(out.totalDownforceN > 0, "Sports net downforce")

		local gRef = Aerodynamics.computeGroundEffectGain(0.10, 0.10, 0.40, 2.0)
		local gLow = Aerodynamics.computeGroundEffectGain(0.06, 0.10, 0.40, 2.0)
		local gStall = Aerodynamics.computeGroundEffectGain(0.04, 0.10, 0.40, 2.0)
		local gChoked = Aerodynamics.computeGroundEffectGain(0.02, 0.10, 0.40, 2.0)
		local gZero = Aerodynamics.computeGroundEffectGain(0.0, 0.10, 0.40, 2.0)
		local gAir = Aerodynamics.computeGroundEffectGain(1.0, 0.10, 0.40, 2.0)
		Harness.assertNear(gRef, 1.0, 1e-9, "gain at ref height")
		Harness.assertTrue(gLow > gRef and gStall > gLow, "gain rises toward stall")
		Harness.assertTrue(gChoked < gStall and gAir < 0.4, "stall drop & airborne decay")
		Harness.assertNear(gZero, 0.5 * gStall, 1e-6, "h=0 clamps to 0.5 * g(x_stall)")
	end)

	Harness.test("Aerodynamics: wind vector, crosswind yaw moment & slipstream", function()
		local sedan, gt = Aerodynamics.PRESETS.Sedan, Aerodynamics.PRESETS.GTTrack
		local outStill, outHead, outTail =
			Aerodynamics.createOutput(), Aerodynamics.createOutput(), Aerodynamics.createOutput()
		Aerodynamics.solveInto(sedan, makeAeroInput(25), outStill)
		local headInp, tailInp = makeAeroInput(25), makeAeroInput(25)
		headInp.windForwardMs, tailInp.windForwardMs = -5, 5
		Aerodynamics.solveInto(sedan, headInp, outHead)
		Aerodynamics.solveInto(sedan, tailInp, outTail)
		Harness.assertTrue(math.abs(outHead.fxN) > math.abs(outStill.fxN), "headwind adds drag")
		Harness.assertTrue(math.abs(outTail.fxN) < math.abs(outStill.fxN), "tailwind cuts drag")

		local crossInp, outCross = makeAeroInput(30), Aerodynamics.createOutput()
		crossInp.windRightMs = 10
		Aerodynamics.solveInto(sedan, crossInp, outCross)
		Harness.assertTrue(outCross.fyN > 0 and outCross.yawMomentNm > 0, "crosswind side & yaw")

		local dClose, airClose = Aerodynamics.computeSlipstream(8, 0, 1.85, 18, 0.35)
		local dFar = Aerodynamics.computeSlipstream(30, 0, 1.85, 18, 0.35)
		local dOff = Aerodynamics.computeSlipstream(8, 2.5, 1.85, 18, 0.35)
		Harness.assertTrue(dClose > dFar and dClose > dOff and airClose > 0, "slipstream decay")

		local draftInp = makeAeroInput(60)
		draftInp.frontRideHeightM, draftInp.rearRideHeightM = gt.refRideHeightM, gt.refRideHeightM
		local cleanGt, draftGt = Aerodynamics.createOutput(), Aerodynamics.createOutput()
		Aerodynamics.solveInto(gt, draftInp, cleanGt)
		draftInp.slipstreamDragReduction, draftInp.dirtyAirDownforceReduction = 0.30, 0.25
		Aerodynamics.solveInto(gt, draftInp, draftGt)
		Harness.assertNear(draftGt.fxN, cleanGt.fxN * 0.70, 1e-4, "30% slipstream drag reduction")
		Harness.assertNear(
			draftGt.totalDownforceN,
			cleanGt.totalDownforceN * 0.75,
			1e-4,
			"25% dirty-air downforce loss"
		)
	end)

	Harness.test("InertiaBallast: calibration, dynamic index & 0.8g brake transfer", function()
		local sedan = InertiaBallast.PRESETS.Sedan
		local cal = makeCal()
		InertiaBallast.computeCalibrationInto(sedan, cal)
		Harness.assertNear(cal.frontAxleToCgM, 1.20, 1e-6, "Sedan a")
		Harness.assertNear(cal.cgToRearAxleM, 1.50, 1e-6, "Sedan b")
		Harness.assertNear(cal.cgLocalZ_M, -0.15, 1e-6, "Sedan CG Z")
		Harness.assertNear(cal.izzKgm2, 2700, 1e-6, "Sedan Izz")
		Harness.assertNear(cal.dynamicIndex, 1.0, 1e-9, "DI = 1.0")
		Harness.assertNear(cal.staticStabilityFactor, 1.55 / 1.10, 1e-6, "Sedan SSF")
		Harness.assertTrue(
			cal.ixxKgm2 >= 450
				and cal.ixxKgm2 <= 650
				and cal.iyyKgm2 >= 2000
				and cal.iyyKgm2 <= 2700,
			"Sedan Ixx/Iyy ranges"
		)
		local compN = InertiaBallast.computeGravityCompForceN(1500, 196.2 * Units.METERS_PER_STUD)
		Harness.assertNear(compN, 1500 * (54.936 - Units.GRAVITY_EARTH_MS2), 1e-3, "Option C grav")

		local lt = makeLt()
		InertiaBallast.solveLoadTransferInto(sedan, -0.8 * Units.GRAVITY_EARTH_MS2, 0, 0.55, lt)
		Harness.assertNear(math.abs(lt.dFzLongN), 2397.18, 25, "0.8g brake transfer ~2.4 kN")
		Harness.assertNear(
			lt.frontAxleLoadN,
			cal.frontAxleLoadN + math.abs(lt.dFzLongN),
			1e-4,
			"front"
		)
		Harness.assertNear(
			lt.frontAxleLoadN + lt.rearAxleLoadN,
			cal.frontAxleLoadN + cal.rearAxleLoadN,
			1e-4,
			"load conserved"
		)

		InertiaBallast.solveLoadTransferInto(sedan, 0, 0.9 * Units.GRAVITY_EARTH_MS2, 0.58, lt)
		Harness.assertNear(lt.dFzLatTotalN, 4697.7, 30, "0.9g lateral transfer ~4.7 kN")
		Harness.assertTrue(lt.flLoadN > lt.frLoadN and lt.rlLoadN > lt.rrLoadN, "outer load")
		InertiaBallast.solveLoadTransferInto(sedan, 0, 2.0 * Units.GRAVITY_EARTH_MS2, 0.55, lt)
		Harness.assertTrue(lt.frLoadN >= 0 and lt.rrLoadN >= 0, "unilateral inside wheel clamp")
	end)

	Harness.test("InertiaBallast: ballast placement solver hits mass, CG & Izz", function()
		local cal = makeCal()
		InertiaBallast.computeCalibrationInto(InertiaBallast.PRESETS.Sedan, cal)
		local bodyMass = 300
		local _, _, bodyIzz = InertiaBallast.computeBoxInertia(bodyMass, 1.80, 1.10, 4.50)
		local layout: InertiaBallast.BallastLayout = {
			front = makeBlock(),
			rear = makeBlock(),
			center = makeBlock(),
			achievedMassKg = 0,
			achievedCgY_M = 0,
			achievedCgZ_M = 0,
			achievedIzzKgm2 = 0,
			saturated = false,
		}
		local inp: InertiaBallast.BallastSolverInput = {
			targetMassKg = 1500,
			targetCgY_M = cal.cgLocalY_M,
			targetCgZ_M = cal.cgLocalZ_M,
			targetIzzKgm2 = cal.izzKgm2,
			bodyMassKg = bodyMass,
			bodyCgY_M = 0.70,
			bodyCgZ_M = 0.0,
			bodyIzzKgm2 = bodyIzz,
			maxHalfLengthM = 2.0,
			maxWidthM = 1.2,
			maxHeightM = 0.30,
		}
		InertiaBallast.solveBallastInto(inp, layout)
		Harness.assertEqual(layout.saturated, false, "Sedan ballast unsaturated")
		Harness.assertNear(layout.achievedMassKg, 1500, 1e-6, "exact target mass")
		Harness.assertNear(layout.achievedCgY_M, 0.55, 1e-6, "exact target CG height")
		Harness.assertNear(layout.achievedCgZ_M, -0.15, 1e-6, "exact target CG Z")
		Harness.assertNear(layout.achievedIzzKgm2, 2700, 1e-3, "exact target Izz")

		local blocks = { layout.front, layout.rear, layout.center }
		local sumM, sumMy, sumMz = bodyMass, bodyMass * inp.bodyCgY_M, bodyMass * inp.bodyCgZ_M
		for _, blk in blocks do
			Harness.assertTrue(
				blk.densityKgM3 <= InertiaBallast.ROBLOX_MAX_DENSITY_KG_M3,
				"density within Roblox 100 RMU/stud^3 cap"
			)
			sumM += blk.massKg
			sumMy += blk.massKg * blk.offset.y
			sumMz += blk.massKg * blk.offset.z
		end
		local cgZ = sumMz / sumM
		local sumIzz = bodyIzz + bodyMass * (inp.bodyCgZ_M - cgZ) ^ 2
		for _, blk in blocks do
			local _, _, selfIzz =
				InertiaBallast.computeBoxInertia(blk.massKg, blk.size.x, blk.size.y, blk.size.z)
			sumIzz += selfIzz + blk.massKg * (blk.offset.z - cgZ) ^ 2
		end
		Harness.assertNear(sumM, 1500, 1e-6, "recomputed mass")
		Harness.assertNear(sumMy / sumM, 0.55, 1e-5, "recomputed CG Y")
		Harness.assertNear(sumIzz, layout.achievedIzzKgm2, 1e-6, "exact match with achieved Izz")
		Harness.assertNear(sumIzz, 2700, 1e-3, "recomputed parallel-axis Izz")

		inp.bodyMassKg, inp.bodyIzzKgm2 = 0, 0
		InertiaBallast.solveBallastInto(inp, layout)
		Harness.assertNear(layout.achievedIzzKgm2, 2700, 1e-3, "pure ballast target Izz")
		inp.targetIzzKgm2 = 50000
		InertiaBallast.solveBallastInto(inp, layout)
		Harness.assertEqual(layout.saturated, true, "unreachable Izz flags saturated")
		Harness.assertFinite(layout.achievedIzzKgm2, "saturated Izz finite")
	end)

	Harness.test("Aero & InertiaBallast: NaN/Inf/zero-speed safety & hot-path perf", function()
		local nan = 0 / 0
		local aeroOut, ltOut = Aerodynamics.createOutput(), makeLt()
		Aerodynamics.solveInto(Aerodynamics.PRESETS.GTTrack, {
			vForwardMs = nan,
			vRightMs = math.huge,
			windForwardMs = -math.huge,
			windRightMs = nan,
			frontRideHeightM = nan,
			rearRideHeightM = -5,
			slipstreamDragReduction = nan,
			dirtyAirDownforceReduction = math.huge,
			airDensityKgM3 = nan,
		}, aeroOut)
		Harness.assertFinite(aeroOut.fxN + aeroOut.fyN + aeroOut.frontLiftN, "NaN-safe aero")

		Aerodynamics.solveInto(Aerodynamics.PRESETS.Sedan, makeAeroInput(0, 0), aeroOut)
		Harness.assertEqual(aeroOut.fxN, 0, "zero speed drag")
		Harness.assertEqual(aeroOut.totalDownforceN, 0, "zero speed downforce")

		InertiaBallast.solveLoadTransferInto(
			InertiaBallast.PRESETS.Sedan,
			nan,
			math.huge,
			nan,
			ltOut
		)
		Harness.assertFinite(ltOut.dFzLongN + ltOut.flLoadN, "NaN-safe load transfer")

		local gt, sedanMass = Aerodynamics.PRESETS.GTTrack, InertiaBallast.PRESETS.Sedan
		local benchInp = makeAeroInput(50, 2)
		benchInp.frontRideHeightM, benchInp.rearRideHeightM = 0.06, 0.08
		benchInp.slipstreamDragReduction = 0.15
		local sink = 0
		local bench = Harness.benchmarkHotPath("AeroAndLoadTransferStep", 5000, function()
			Aerodynamics.solveInto(gt, benchInp, aeroOut)
			InertiaBallast.solveLoadTransferInto(sedanMass, -6.5, 8.0, 0.55, ltOut)
			sink += aeroOut.fxN + ltOut.flLoadN
		end, 0.05, 128)
		Harness.assertFinite(sink, "benchmark sink")
		print(
			string.format(
				"[BENCH] %s: p95=%.5f ms gc=%.2f KB",
				bench.label,
				bench.p95Ms,
				bench.gcDeltaKb
			)
		)
	end)
end

return table.freeze(AeroBallastTests)
