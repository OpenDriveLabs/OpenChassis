--!strict

local MF = require("../src/MagicFormula61")
local TR = require("../src/TireRelaxation")

type QuarterCarCfg = {
	steps: number,
	v0: number?,
	w0: number?,
	slopeX: number?,
	slopeY: number?,
	brake: number?,
	driveFn: ((number) -> number)?,
	substeps: number?,
	stopAtRest: boolean?,
}

local MagicFormula61Tests = {}

local function runQuarterCar(p: TR.RelaxationParams, cfg: QuarterCarCfg)
	local m, dt, g = 375, 1 / 60, 9.81
	local slopeX, slopeY = cfg.slopeX or 0, cfg.slopeY or 0
	local st = TR.createState(cfg.w0 or 0)
	local fz = m * g * math.cos(math.atan(slopeX))
	local gx, gy = -m * g * math.sin(math.atan(slopeX)), -m * g * math.sin(math.atan(slopeY))
	local re = p.radius - (fz / p.verticalStiffness) / 3
	local vx, vy, x, y, prevFx, lastFx, flips, maxF, maxSlip = cfg.v0 or 0, 0, 0, 0, 0, 0, 0, 0, 0
	local driveFn, brake = cfg.driveFn, cfg.brake or 0

	for k = 0, cfg.steps - 1 do
		local td = if driveFn ~= nil then driveFn(k) else 0
		local fx, fy = TR.stepWheel(p, st, vx, vy, fz, 1, 1, td, brake, dt, cfg.substeps)
		vx, vy = vx + ((fx + gx) / m) * dt, vy + ((fy + gy) / m) * dt
		x, y = x + vx * dt, y + vy * dt
		if math.sign(fx) ~= math.sign(prevFx) then
			flips += 1
		end
		prevFx, lastFx = fx, fx
		maxF = math.max(maxF, math.sqrt(fx * fx + fy * fy))
		maxSlip = math.max(maxSlip, math.abs(st.omega * re - vx))
		if cfg.stopAtRest and vx <= 0.01 and k > 2 then
			break
		end
	end
	return vx, vy, x, y, lastFx, flips, maxF, maxSlip, fz
end

function MagicFormula61Tests.register(Harness: any)
	local H = Harness

	H.test("MagicFormula61: Sedan PAC02 v3 reference points (LFZO=0.81, Fz=4850 N)", function()
		local c, out = MF.SEDAN_PAC02, MF.newOutput()
		local inp: MF.TireInput = { fz = 4850, kappa = 0, alpha = 0, gamma = 0 }

		MF.solveInto(c, inp, out)
		H.assertNear(math.abs(out.kya), 76959, 50, "|Ky_alpha| = 76.96 kN/rad")
		H.assertNear(out.kxk, 114284, 50, "Kx_kappa = 114.3 kN")
		H.assertNear(out.muy, 1.007, 0.002, "baseline mu_y = 1.007")
		H.assertNear(out.mux, 1.135, 0.002, "baseline mu_x = 1.135")
		local fyZero = out.fy0

		local latPoints = {
			{ deg = 5, fy = 4204, mu = 4204 / 4850, label = "5 deg" },
			{ deg = 10.57, fy = 4712, mu = 0.972, label = "+10.57 deg peak" },
			{ deg = -11.83, fy = 5052, mu = 1.042, label = "-11.83 deg peak" },
		}
		for _, pt in latPoints do
			inp.alpha = math.rad(pt.deg)
			MF.solveInto(c, inp, out)
			H.assertNear(math.abs(out.fy0), pt.fy, 5, "|Fy0| @ " .. pt.label)
			H.assertNear(math.abs(out.fy0) / 4850, pt.mu, 0.002, "mu_y @ " .. pt.label)
		end

		inp.alpha = 0
		local longPoints =
			{ { k = 0.142, fx = 5507 }, { k = 0.5, fx = 4609 }, { k = 1.0, fx = 3966 } }
		for _, pt in longPoints do
			inp.kappa = pt.k
			MF.solveInto(c, inp, out)
			H.assertNear(out.fx0, pt.fx, 5, "Fx0 @ kappa=" .. tostring(pt.k))
		end
		inp.kappa = 0.142
		MF.solveInto(c, inp, out)
		H.assertNear(out.fx0 / 4850, 1.135, 0.002, "peak mu_x = 1.135")

		inp.kappa, inp.alpha, inp.gamma = 0, 0, math.rad(1)
		MF.solveInto(c, inp, out)
		H.assertNear(math.abs(out.fy0 - fyZero), 83.9, 2.0, "camber thrust 1 deg = 83.9 N")

		local sigX, sigY = MF.relaxationLengths(c, 4850, 0)
		H.assertNear(sigX, 1.003, 0.005, "sigma_kappa = 1.003 m")
		H.assertNear(sigY, 0.536, 0.005, "sigma_alpha = 0.536 m")
	end)

	H.test("MagicFormula61: inflation pressure sensitivity (160..280 kPa)", function()
		local c, out = MF.SEDAN_PAC02, MF.newOutput()
		local inp: MF.TireInput = { fz = 4850, kappa = 0, alpha = 0, gamma = 0 }
		local rows = {
			{ p = 160000, cz = 227.2, kxk = 128.4, mux = 1.158, kya = 89.3, muy = 1.021 },
			{ p = 190000, cz = 254.0, kxk = 120.5, mux = 1.148, kya = 83.2, muy = 1.016 },
			{ p = 220000, cz = 280.8, kxk = 114.3, mux = 1.135, kya = 77.0, muy = 1.007 },
			{ p = 250000, cz = 307.6, kxk = 109.6, mux = 1.120, kya = 70.7, muy = 0.994 },
			{ p = 280000, cz = 334.4, kxk = 106.6, mux = 1.103, kya = 64.4, muy = 0.977 },
		}
		for _, r in rows do
			inp.pressurePa = r.p
			MF.solveInto(c, inp, out)
			local tag = tostring(r.p)
			H.assertNear(MF.verticalStiffness(c, r.p) / 1000, r.cz, 0.2, "Cz " .. tag)
			H.assertNear(out.kxk / 1000, r.kxk, 0.2, "Kxk " .. tag)
			H.assertNear(out.mux, r.mux, 0.002, "mux " .. tag)
			H.assertNear(math.abs(out.kya) / 1000, r.kya, 0.2, "|Kya| " .. tag)
			H.assertNear(out.muy, r.muy, 0.002, "muy " .. tag)
		end
	end)

	H.test("MagicFormula61: combined slip Gxa/Gyk friction ellipse and Mz trail", function()
		local raw = table.clone(MF.SEDAN_PAC02)
		raw.FITTYP, raw.RBX1, raw.RBX2, raw.RCX1 = 61, 12.0, 10.0, 1.0
		raw.RBY1, raw.RBY2, raw.RCY1 = 10.0, 8.0, 1.0
		raw.QBZ1, raw.QCZ1, raw.QDZ1, raw.QEZ1, raw.PPZ1, raw.SSZ1 =
			10.5, 1.25, 0.0895, -0.5, 0.4, 0.02
		local c = MF.prepare(raw)

		local pureX = MF.solve(c, { fz = 4850, kappa = 0.142, alpha = 0, gamma = 0 })
		local pureY = MF.solve(c, { fz = 4850, kappa = 0, alpha = math.rad(10.57), gamma = 0 })
		H.assertNear(pureX.gxa, 1, 1e-9, "pure longitudinal Gxa == 1")
		H.assertNear(pureY.gyk, 1, 1e-9, "pure lateral Gyk == 1")

		local comb = MF.solve(c, { fz = 4850, kappa = 0.142, alpha = math.rad(10.57), gamma = 0 })
		H.assertTrue(comb.gxa > 0 and comb.gxa < 1, "combined 0 < Gxa < 1")
		H.assertTrue(comb.gyk > 0 and comb.gyk < 1, "combined 0 < Gyk < 1")
		H.assertTrue(math.abs(comb.fx) < math.abs(comb.fx0), "|Fx| < |Fx0|")
		H.assertTrue(math.abs(comb.fy) < math.abs(comb.fy0), "|Fy| < |Fy0|")
		H.assertTrue((comb.fx / pureX.fx0) ^ 2 + (comb.fy / pureY.fy0) ^ 2 <= 1.0, "ellipse <= 1")

		local mz4 = MF.solve(c, { fz = 4850, kappa = 0, alpha = math.rad(4), gamma = 0 })
		local mz10 = MF.solve(c, { fz = 4850, kappa = 0, alpha = math.rad(10.6), gamma = 0 })
		H.assertTrue(math.abs(mz4.mz0) > math.abs(mz10.mz0), "|Mz0| peaks before Fy peak")
		H.assertTrue(mz4.t > mz10.t, "pneumatic trail shrinks toward limit")

		local tLow = MF.solve(
			c,
			{ fz = 4850, kappa = 0, alpha = math.rad(2), gamma = 0, pressurePa = 160000 }
		).t
		local tHigh = MF.solve(
			c,
			{ fz = 4850, kappa = 0, alpha = math.rad(2), gamma = 0, pressurePa = 280000 }
		).t
		H.assertTrue(tHigh < tLow, "higher pressure shortens pneumatic trail")
	end)

	H.test("TireRelaxation: implicit stability, 15% slope, locked brake, >=4 substeps", function()
		local p, st = TR.SEDAN_PARAMS, TR.createState(0)
		local sx = 0
		for _ = 1, 200 do
			sx = TR.stepDeflection(p, st, 20, -2, 0, 1 / 60)
		end
		H.assertNear(sx, 0.1, 1e-3, "steady-state deflection sx -> 0.1")

		local bigSx, bigSy = TR.stepDeflection(p, st, 100, -10, 5, 1.0)
		H.assertFinite(bigSx + bigSy, "implicit relaxation finite at dt=1s")

		-- 15% long + 10% lat slope hold over 10 s (600 steps @ 60 Hz)
		local svx, svy, sxP, syP, sFx, _, sMaxF, _, sFz =
			runQuarterCar(p, { steps = 600, slopeX = 0.15, slopeY = 0.10, brake = 3000 })
		H.assertTrue(math.sqrt(sxP * sxP + syP * syP) < 0.02, "slope disp < 2 cm (zero creep)")
		H.assertTrue(math.abs(svx) < 1e-3 and math.abs(svy) < 1e-3, "slope velocities -> 0")
		H.assertNear(sFx, 375 * 9.81 * math.sin(math.atan(0.15)), 5, "slope Fx = mg*sin(theta)")
		H.assertTrue(sMaxF <= TR.effectiveMu(p, sFz, 1) * sFz + 1e-3, "slope total-force clamp")

		-- Locked braking from 25 m/s: matches analytical distance & never exceeds mu * Fz
		local re0 = p.radius - (375 * 9.81 / p.verticalStiffness) / 3
		local _, _, brakeDist, _, _, _, brakeMaxF, _, brakeFz = runQuarterCar(
			p,
			{ steps = 600, v0 = 25, w0 = 25 / re0, brake = 5000, stopAtRest = true }
		)
		local muSlide = TR.effectiveMu(p, brakeFz, 1) * p.muSlideRatio
		H.assertNear(brakeDist, (25 * 25) / (2 * muSlide * 9.81), 1.5, "locked brake distance")
		H.assertTrue(
			brakeMaxF <= TR.effectiveMu(p, brakeFz, 1) * brakeFz + 1e-3,
			"locked brake respects total-force clamp"
		)

		-- Light wheel + stiff tire alternating +/- torque: enforced >= 4 substeps eliminates oscillations
		local hard = table.clone(p :: any) :: TR.RelaxationParams
		hard.wheelInertia, hard.slipStiffnessX, hard.relaxX = 0.4, 200000, 0.4
		local altTorque = function(k: number): number
			return if (math.floor(k / 20) % 2) == 1 then 900 else -600
		end
		local _, _, _, _, _, flips4, _, slip4 = runQuarterCar(
			hard,
			{ steps = 240, v0 = 30, w0 = 30 / re0, driveFn = altTorque, substeps = 1 }
		)
		local _, _, _, _, _, flips8, _, slip8 = runQuarterCar(
			hard,
			{ steps = 240, v0 = 30, w0 = 30 / re0, driveFn = altTorque, substeps = 8 }
		)
		H.assertEqual(flips4, 12, "enforced >= 4 substeps yields exact 12 flips (no oscillation)")
		H.assertEqual(flips8, 12, "8 substeps yields exact 12 flips")
		H.assertTrue(slip4 < 7.5 and slip8 < 3.6, "max slip matches v3 reference (6.97 / 3.40)")

		local out = TR.newOutput()
		local airIn: TR.WheelStepInput = {
			vx = 10,
			vy = 2,
			fz = 0,
			muScale = 1,
			crrScale = 1,
			driveTorque = 0,
			brakeTorque = 100,
		}
		TR.stepWheelInto(p, st, airIn, 1 / 60, out)
		H.assertEqual(out.fx + out.fy + st.defX, 0, "airborne forces and deflection == 0")
	end)

	H.test("Safety: NaN, Inf, zero-load, and dt <= 0 guards", function()
		local nan, c, out = 0 / 0, MF.SEDAN_PAC02, MF.newOutput()
		local badInputs: { MF.TireInput } = {
			{ fz = 0, kappa = 0.1, alpha = 0.1, gamma = 0 },
			{ fz = -500, kappa = 0.1, alpha = 0.1, gamma = 0 },
			{ fz = nan, kappa = 0.1, alpha = 0.1, gamma = 0 },
			{ fz = 4850, kappa = math.huge, alpha = nan, gamma = 0 },
			{ fz = 4850, kappa = 0.1, alpha = 0.1, gamma = 0, vx = -math.huge },
			{ fz = 4850, kappa = 0.1, alpha = 0.1, gamma = 0, pressurePa = 0 },
			{ fz = 4850, kappa = 0.1, alpha = 0.1, gamma = 0, pressurePa = nan },
		}
		for idx, bad in badInputs do
			MF.solveInto(c, bad, out)
			H.assertFinite(out.fx + out.fy + out.mz, "bad MF61 finite #" .. tostring(idx))
			H.assertEqual(out.fx, 0, "bad MF61 fx==0 #" .. tostring(idx))
		end

		local p, st = TR.SEDAN_PARAMS, TR.createState(nan)
		st.defX, st.defY = nan, math.huge
		local fx0, fy0, sat0 = TR.stepWheel(p, st, 10, 1, 4000, 1, 1, 100, 0, 0, 4)
		H.assertEqual(fx0 + fy0 + sat0, 0, "dt=0 returns zero")
		H.assertFinite(st.defX + st.defY + st.omega, "NaN/Inf state sanitized")
		local fxB, fyB = TR.stepWheel(p, st, nan, math.huge, 4000, 1, 1, 0, 0, 1 / 60, 4)
		H.assertEqual(fxB + fyB, 0, "NaN/Inf velocities return zero")
	end)

	H.test("HotPath Perf: 5,000 MF61 + TireRelaxation steps within p95 & GC budget", function()
		local c, mfOut = MF.SEDAN_PAC02, MF.newOutput()
		local mfIn: MF.TireInput = { fz = 4850, kappa = 0.08, alpha = 0.06, gamma = 0.01 }
		local p, st, sink = TR.SEDAN_PARAMS, TR.createState(50), 0

		local mfBench = H.benchmarkHotPath("MF61SolveInto", 5000, function(i: number)
			mfIn.kappa = 0.05 + (i % 10) * 0.01
			MF.solveInto(c, mfIn, mfOut)
			sink += mfOut.fx + mfOut.fy + mfOut.mz
		end, 0.05, 4)

		local relBench = H.benchmarkHotPath("TireRelaxationStepWheel", 5000, function()
			local fx, fy = TR.stepWheel(p, st, 20, 0.5, 4000, 1, 1, 300, 0, 1 / 60, 4)
			sink += fx + fy
		end, 0.05, 4)

		H.assertFinite(sink, "hot-path benchmark sink")
		print(
			string.format(
				"[BENCH] %s: p95=%.5f ms gc=%.2f KB | %s: p95=%.5f ms gc=%.2f KB",
				mfBench.label,
				mfBench.p95Ms,
				mfBench.gcDeltaKb,
				relBench.label,
				relBench.p95Ms,
				relBench.gcDeltaKb
			)
		)
	end)
end

return table.freeze(MagicFormula61Tests)
