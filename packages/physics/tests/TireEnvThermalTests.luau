--!strict

local TireCatalog = require("../src/TireCatalog")
local TireEnveloping = require("../src/TireEnveloping")
local TireThermal = require("../src/TireThermal")

local TC, TE, TT = TireCatalog, TireEnveloping, TireThermal
local TireEnvThermalTests = {}

local function stepZ(x: number): number
	return if x >= 0 then 0.15 else 0
end

local function eIn(
	zL: number,
	zC: number,
	zT: number,
	fz: number,
	span: number?,
	vx: number?
): TireEnveloping.EnvelopingInput
	return {
		leadingHeightM = zL,
		centerHeightM = zC,
		trailingHeightM = zT,
		normalLoadN = fz,
		sampleHalfSpanM = span,
		longitudinalSpeedMs = vx,
	}
end

local function tIn(
	fx: number,
	fy: number,
	vsx: number,
	vsy: number,
	fz: number,
	v: number,
	waterM: number?
): TireThermal.ThermalInput
	return {
		fxN = fx,
		fyN = fy,
		slipVelXMs = vsx,
		slipVelYMs = vsy,
		normalLoadN = fz,
		speedMs = v,
		ambientTempC = 20,
		roadTempC = 22,
		rimTempC = 25,
		waterDepthM = waterM or 0,
	}
end

function TireEnvThermalTests.register(Harness: any)
	local near, ok, eq, fin =
		Harness.assertNear, Harness.assertTrue, Harness.assertEqual, Harness.assertFinite

	Harness.test("TireEnveloping: 0.15 m step smoothing, curb braking, ramp & pothole", function()
		local cfg, fz, span = TE.PRESETS.Sedan, 4850, 0.056
		local flat = TE.solve(cfg, eIn(0.25, 0.25, 0.25, fz))
		near(flat.zEff, 0.25, 1e-9, "flat zEff")
		near(flat.slopeEff, 0, 1e-9, "flat slopeEff")
		near(flat.longitudinalImpactForceN, 0, 1e-9, "flat zero impact")
		near(flat.verticalForceN, fz, 1e-9, "flat full Fz")

		local ramp = TE.solve(cfg, eIn(0.10 * span, 0, -0.10 * span, fz, span))
		near(ramp.zEff, 0, 1e-9, "ramp zEff")
		near(ramp.slopeEff, 0.10, 1e-6, "ramp exact slope")

		local hole = TE.solve(cfg, eIn(0, -0.10, 0, fz, span))
		near(hole.zEff, 0, 1e-9, "narrow pothole bridged")
		near(hole.slopeEff, 0, 1e-9, "pothole zero slope")

		local out, state = TE.newOutput(), TE.createState(0)
		local prevZ, maxJump, minFx, minFz = 0, 0, 0, fz
		local vMs, dt, x = 6.0, 1 / 120, -0.25
		while x <= 0.35 do
			local inp = eIn(stepZ(x + 0.07), stepZ(x), stepZ(x - 0.07), fz, 0.07, vMs)
			TE.stepInto(cfg, state, inp, dt, out)
			maxJump = math.max(maxJump, math.abs(out.zEff - prevZ))
			minFx = math.min(minFx, out.longitudinalImpactForceN)
			minFz = math.min(minFz, out.verticalForceN)
			local n2 = out.normalForward * out.normalForward + out.normalUp * out.normalUp
			local fMag = math.sqrt(out.longitudinalImpactForceN ^ 2 + out.verticalForceN ^ 2)
			near(n2, 1, 1e-9, "unit normal")
			near(fMag, fz, 1e-6, "normal force conservation")
			prevZ = out.zEff
			x += vMs * dt
		end
		ok(maxJump < 0.04, "0.15 m step smoothed below 0.04 m per step")
		ok(out.zEff > 0.145 and out.zEff <= 0.15 + 1e-6, "settles on 0.15 m plateau")
		ok(minFx < -500, "curb climb generates retarding longitudinal force")
		ok(minFz < fz * 0.98, "curb tilt reduces vertical launch force")

		local offs, hts = { -0.10, -0.05, 0, 0.05, 0.10 }, { 0, 0, 0, 0.15, 0.15 }
		TE.solveMultiSampleInto(cfg, offs, hts, 5, fz, out)
		ok(out.zEff > 0.05 and out.zEff < 0.12, "5-sample halves sharp step height")
		ok(out.slopeEff > 0 and out.longitudinalImpactForceN < 0, "5-sample curb braking")
		ok(out.peakHeightReductionM > 0.03, "5-sample peak height reduction")

		local rev = TE.solve(cfg, eIn(0, 0, 0.15, fz, 0.07))
		ok(rev.slopeEff < 0 and rev.longitudinalImpactForceN > 0, "reverse curb symmetry")
	end)

	Harness.test("TireThermal: 3-node warm-up, cooling & ideal-gas hot pressure rise", function()
		-- Exact textbook example (05 §5.4): 220 kPa gauge @ 20 C -> 263.845 kPa @ 60 C
		local hot60, abs60 = TT.computeHotPressurePa(220000, 20, 60)
		near(hot60, 263845.14, 1.0, "ideal gas 220 kPa @ 20->60 C")
		near(abs60, hot60 + TT.ATMOSPHERIC_PRESSURE_PA, 1e-6, "absolute pressure offset")
		near(TT.computeHotPressurePa(220000, 20, 20), 220000, 1e-9, "pHot == pCold at Tref")

		local cfg = TT.PRESETS.Sport
		local s60, s240 = TT.createState(20, 0), TT.createState(20, 0)
		local o60, o240 = TT.newOutput(), TT.newOutput()
		local inp = tIn(2000, 3500, 2.0, 2.5, 4850, 25, 0)
		for _ = 1, 60 * 30 do
			TT.stepInto(cfg, s60, inp, 1 / 60, o60)
		end
		for _ = 1, 240 * 30 do
			TT.stepInto(cfg, s240, inp, 1 / 240, o240)
		end

		near(o60.slipPowerW, 2000 * 2.0 + 3500 * 2.5, 1e-6, "slip power |Fx*vsx| + |Fy*vsy|")
		ok(o60.hysteresisPowerW > 1000, "rolling hysteresis power positive")
		ok(o60.treadTempC > o60.carcassTempC and o60.carcassTempC > o60.gasTempC, "node gradient")
		ok(o60.gasTempC > 28, "gas core warmed well above ambient")
		ok(o60.hotPressurePa > cfg.coldPressurePa + 8000, "ideal gas hot pressure rise")
		ok(o60.wear > 0.01 and o60.wear < 1, "wear progresses in (0, 1)")
		ok(o60.remainingTreadDepthM < cfg.initialTreadDepthM, "tread depth shrinks with wear")
		near(o60.treadTempC, o240.treadTempC, 0.5, "60 Hz vs 240 Hz thermal consistency")

		local peakTread, coolIn = o60.treadTempC, tIn(0, 0, 0, 0, 0, 20, 0)
		for _ = 1, 60 * 30 do
			TT.stepInto(cfg, s60, coolIn, 1 / 60, o60)
		end
		ok(o60.treadTempC < peakTread - 20 and o60.treadTempC >= 19.9, "monotonic cooling")
	end)

	Harness.test("TireThermal: grip peak at optimal temp, cold/overheat drop & wear", function()
		local street, sport, slick = TT.PRESETS.Street, TT.PRESETS.Sport, TT.PRESETS.Slick
		near(TT.computeThermalGripMultiplier(sport, sport.optimalTempC), 1.0, 1e-9, "Sport peak")
		local coldS = TT.computeThermalGripMultiplier(sport, 15)
		local hotS = TT.computeThermalGripMultiplier(sport, 155)
		ok(coldS < 0.90 and coldS >= sport.minThermalGripMult, "cold grip drop")
		ok(hotS < 0.90 and hotS >= sport.minThermalGripMult, "overheated grip drop")
		local slickCold = TT.computeThermalGripMultiplier(slick, 20)
		local streetCold = TT.computeThermalGripMultiplier(street, 20)
		ok(slickCold < streetCold - 0.25, "cold slick far slicker than street")

		local st = TT.createState(75, 0.95)
		local out = TT.step(sport, st, tIn(5000, 5000, 10, 10, 5000, 30, 0), 10.0)
		eq(out.wear, 1, "wear clamps at 1.0")
		near(out.remainingTreadDepthM, 0, 1e-9, "zero tread at wear = 1")
		ok(out.wearGripMultiplier < 0.9, "fully worn tire loses dry grip")
	end)

	Harness.test("TireThermal: wet film and Horne aquaplaning at high speed", function()
		local street, slick = TT.PRESETS.Street, TT.PRESETS.Slick
		local dryM, dryA = TT.computeWetGripMultiplier(street, 60, 220000, 0, 0.008)
		near(dryM, 1, 1e-9, "dry road grip == 1")
		near(dryA, 0, 1e-9, "dry road zero aquaplaning")

		local vpLow = TT.computeAquaplaningSpeedMs(160000, 0.004, 0.008, 0.5)
		local vpHigh = TT.computeAquaplaningSpeedMs(280000, 0.004, 0.008, 0.5)
		ok(vpHigh > vpLow * 1.25, "higher pressure raises Horne hydroplaning speed")

		local slowM, slowA = TT.computeWetGripMultiplier(street, 8, 220000, 0.005, 0.008)
		local fastM, fastA = TT.computeWetGripMultiplier(street, 40, 220000, 0.005, 0.008)
		near(slowA, 0, 1e-9, "slow speed no aquaplaning")
		near(slowM, street.wetRetention, 1e-4, "slow standing water wet retention")
		ok(fastA > 0.95 and fastM < 0.15, "40 m/s in 5 mm standing water aquaplanes")

		local vpFresh = TT.computeAquaplaningSpeedMs(220000, 0.004, 0.008, 0.5)
		local vpWorn = TT.computeAquaplaningSpeedMs(220000, 0.004, 0.001, 0.5)
		local vpSlick = TT.computeAquaplaningSpeedMs(220000, 0.004, 0, 0)
		ok(vpFresh > vpWorn and vpWorn > vpSlick, "fresh > worn > slick hydroplaning speed")
		ok(
			TT.computeWetGripMultiplier(slick, 20, 190000, 0.005, 0) < 0.15,
			"slick aquaplanes early"
		)
	end)

	Harness.test("TireCatalog: frozen .tir-grounded presets and physical invariants", function()
		ok(table.isfrozen(TC) and table.isfrozen(TC.PRESETS), "catalog frozen")
		eq(#TC.PRESET_IDS, 8, "8 catalog presets")
		local surfs = {
			"Asphalt",
			"Concrete",
			"WetAsphalt",
			"Gravel",
			"Dirt",
			"Mud",
			"Sand",
			"Snow",
			"Ice",
		}
		for _, id in TC.PRESET_IDS do
			local p = TC.tryGet(id)
			ok(p ~= nil, "preset exists: " .. id)
			if p ~= nil then
				ok(table.isfrozen(p) and table.isfrozen(p.surfaceGripMultipliers), id .. " frozen")
				ok(p.nominalRadiusM > p.rimRadiusM and p.rimRadiusM > 0, id .. " R0 > R_rim")
				ok(
					p.sectionWidthM > 0.1 and p.aspectRatio > 0.2 and p.verticalStiffnessNm > 1e5,
					id
				)
				local pOk = p.minPressurePa > 0
					and p.minPressurePa < p.nominalPressurePa
					and p.nominalPressurePa < p.maxPressurePa
				ok(pOk, id .. " pressure bounds")
				ok(p.optimalTempMinC < p.optimalTempC and p.optimalTempC < p.optimalTempMaxC, id)
				for _, s in surfs do
					local m = TC.getSurfaceGripMultiplier(p, s)
					ok(m > 0 and m <= 1.2, id .. "." .. s)
				end
			end
		end

		local street, sport = TC.get("Street"), TC.get("Sport")
		local semi, slick = TC.get("SemiSlick"), TC.get("Slick")
		local rally, mud = TC.get("RallyGravel"), TC.get("OffRoadMud")
		local truck, rft = TC.get("HeavyTruck"), TC.get("RunFlat")
		near(sport.nominalRadiusM, 0.344, 1e-6, "Sport Chrono R0")
		near(sport.verticalStiffnessNm, 280835, 1e-6, "Sport Chrono Cz")
		ok(slick.muPeakDry > semi.muPeakDry and semi.muPeakDry > sport.muPeakDry, "dry mu order")
		ok(sport.muPeakDry > street.muPeakDry and street.muPeakDry > truck.muPeakDry, "truck mu")
		ok(truck.nominalPressurePa >= 750000 and truck.verticalStiffnessNm >= 800000, "TBR specs")
		local mudMu = mud.muPeakDry * mud.surfaceGripMultipliers.Mud
		local streetMudMu = street.muPeakDry * street.surfaceGripMultipliers.Mud
		ok(mudMu > streetMudMu, "OffRoadMud beats Street in mud")
		local rallyGravel = rally.muPeakDry * rally.surfaceGripMultipliers.Gravel
		local slickGravel = slick.muPeakDry * slick.surfaceGripMultipliers.Gravel
		ok(rallyGravel > slickGravel, "RallyGravel beats Slick on gravel")
		eq(rft.runFlatSupported, true, "RunFlat flag")
		eq(TC.clampPressurePa(rft, 0), 0, "RunFlat 0 Pa allowed")
		eq(TC.clampPressurePa(street, 0), street.minPressurePa, "Street clamps min p")

		local w, hsw, r0 = TC.parseMetricSize("245/40 R18")
		near(w, 0.245, 1e-6, "parse width")
		near(hsw, 0.098, 1e-6, "parse sidewall")
		near(r0, 0.3266, 1e-4, "parse R0")
		local bw, bh, br = TC.parseMetricSize("invalid")
		eq(bw + bh + br, 0, "invalid size returns 0")
	end)

	Harness.test("NaN, Inf, zero-dt safety & 4-corner hot-path benchmark", function()
		local nan = 0 / 0
		local eCfg, eState, eOut = TE.PRESETS.Sedan, TE.createState(0), TE.newOutput()
		TE.stepInto(eCfg, eState, eIn(nan, math.huge, -math.huge, nan, -5, nan), 0, eOut)
		fin(eOut.zEff, "env NaN zEff")
		fin(eOut.slopeEff, "env NaN slope")
		fin(eOut.longitudinalImpactForceN, "env NaN Fx")
		fin(eOut.verticalForceN, "env NaN Fz")

		local tCfg, tState, tOut = TT.PRESETS.Sport, TT.createState(nan, nan), TT.newOutput()
		local badT = tIn(nan, math.huge, -math.huge, nan, -1000, nan, nan)
		badT.ambientTempC = nan
		TT.stepInto(tCfg, tState, badT, 0, tOut)
		fin(tOut.treadTempC, "thermal NaN tread")
		fin(tOut.hotPressurePa, "thermal NaN pressure")
		fin(tOut.totalGripMultiplier, "thermal NaN grip")
		fin(tOut.aquaplaningRatio, "thermal NaN aqua")
		TT.stepInto(tCfg, tState, tIn(0, 0, 0, 0, 4850, 20, 0), -1, tOut)
		fin(tOut.treadTempC, "thermal negative dt")

		local envIn = eIn(0.05, 0.01, 0, 4850, 0.07, 20)
		local thIn = tIn(1200, 2400, 1.2, 1.8, 4850, 20, 0.002)
		local sp, sink = TC.get("Sport"), 0
		local bench = Harness.benchmarkHotPath("TireEnvThermal4Corner", 2000, function()
			for _ = 1, 4 do
				TE.stepInto(eCfg, eState, envIn, 1 / 60, eOut)
				TT.stepInto(tCfg, tState, thIn, 1 / 60, tOut)
				sink += eOut.zEff + tOut.totalGripMultiplier * TC.getSurfaceGripMultiplier(
					sp,
					"WetAsphalt"
				)
			end
		end, 0.10, 128)
		fin(sink, "benchmark sink")
		print(
			string.format(
				"[BENCH] %s: p95=%.5f ms gcDelta=%.2f KB",
				bench.label,
				bench.p95Ms,
				bench.gcDeltaKb
			)
		)
	end)
end

return table.freeze(TireEnvThermalTests)
