--!strict

local TireFeedback = require("../src/TireFeedback")

local TF = TireFeedback
local CFG = TF.DEFAULT_CONFIG

local TireFeedbackTests = {}

local function makeInput(overrides: { [string]: any }?): TireFeedback.FeedbackInput
	local base: TireFeedback.FeedbackInput = {
		grounded = true,
		normalLoadN = 4850,
		fxN = 0,
		fyN = 0,
		vxMs = 15,
		vyMs = 0,
		slipVxMs = 0,
		slipVyMs = 0,
		saturationU = 0,
		treadTempC = 90,
		flatRatio = 0,
		rimBottomedOut = false,
		wetness = 0,
		surfaceName = "Asphalt",
		tireWidthM = nil,
	}
	if overrides ~= nil then
		for k, v in overrides do
			(base :: any)[k] = v
		end
	end
	return base
end

local function solve(overrides: { [string]: any }?): TireFeedback.FeedbackOutput
	return TF.solve(CFG, makeInput(overrides))
end

function TireFeedbackTests.register(Harness: any)
	local near, ok, eq, fin =
		Harness.assertNear, Harness.assertTrue, Harness.assertEqual, Harness.assertFinite

	Harness.test("TireFeedback: slip dissipation power & parking-creep silence", function()
		-- Reference burnout (04-tires/17 §17.2): Fx = 3300 N, Vsx = 15 m/s => P_slip = 49.5 kW
		local b = solve({ fxN = 3300, slipVxMs = 15, saturationU = 1.8, treadTempC = 145 })
		near(b.slipSpeedMs, 15, 1e-9, "burnout slip speed")
		near(b.slipPowerW, 49500, 1e-6, "burnout slip power 49.5 kW")
		ok(b.smokeRate > 0.95, "burnout thick smoke")
		near(b.skidmarkOpacity, 1.0, 1e-9, "burnout full skidmark opacity")
		near(b.skidmarkWidthMeters, CFG.tireWidthM, 1e-9, "skidmark width == tire width")

		local c = solve({ fxN = -2000, fyN = 3000, slipVxMs = -4, slipVyMs = 3, saturationU = 1.2 })
		near(c.slipSpeedMs, 5, 1e-9, "combined 3-4-5 slip speed")
		near(c.slipPowerW, 17000, 1e-6, "combined slip power |Fx*Vsx + Fy*Vsy|")

		-- Parking creep (~2 km/h): high u, tiny Vs => zero squeal/smoke/skid
		local cr = solve({
			fxN = 400,
			fyN = 600,
			vxMs = 0.55,
			slipVxMs = 0.2,
			slipVyMs = 0.5,
			saturationU = 1.5,
		})
		eq(cr.squealVolume, 0, "parking creep silent squeal")
		eq(cr.squealPitchShift, 0, "parking creep zero pitch shift")
		eq(cr.smokeRate, 0, "parking creep zero smoke")
		eq(cr.skidmarkOpacity, 0, "parking creep zero skidmark")
	end)

	Harness.test("TireFeedback: squeal threshold, pitch ramp & surface suppression", function()
		local lowU = solve({ slipVyMs = 5, saturationU = 0.70 })
		eq(lowU.squealVolume, 0, "squeal off below u=0.75")
		eq(lowU.squealPitchShift, 0, "pitch shift zero below u=0.75")

		local lowV = solve({ slipVyMs = 1.4, saturationU = 1.4 })
		eq(lowV.squealVolume, 0, "squeal off below Vs=1.5 m/s")

		local mid = solve({ slipVyMs = 4.5, saturationU = 1.15 })
		local hi = solve({ slipVyMs = 14.0, saturationU = 1.70 })
		local conc = solve({ slipVyMs = 14.0, saturationU = 1.70, surfaceName = "Concrete" })
		ok(mid.squealVolume > 0 and mid.squealVolume < 1, "mid-slip squeal in (0, 1)")
		ok(hi.squealVolume > mid.squealVolume, "squeal ramps with saturation")
		near(hi.squealVolume, 1.0, 1e-9, "full asphalt squeal hits 1.0")
		ok(hi.squealPitchShift > mid.squealPitchShift, "pitch shift rises with slip speed")
		ok(hi.squealPitchShift <= CFG.squealMaxPitchShift + 1e-9, "pitch shift bounded")
		ok(conc.squealVolume > 0.9, "concrete preserves stick-slip squeal")

		for _, surf in { "Dirt", "Grass", "Snow", "Gravel", "Sand", "Mud", "Ice", "Water" } do
			local off = solve({ slipVyMs = 12, saturationU = 1.8, surfaceName = surf })
			eq(off.squealVolume, 0, surf .. " suppresses squeal volume")
			eq(off.squealPitchShift, 0, surf .. " suppresses squeal pitch shift")
		end

		local wet = solve({ slipVyMs = 12, saturationU = 1.8, wetness = 1.0 })
		eq(wet.squealVolume, 0, "drenched asphalt suppresses stick-slip squeal")
	end)

	Harness.test("TireFeedback: smoke ramp with slip power, tread temp & thermal lag", function()
		eq(solve({ fxN = 1000, slipVxMs = 10, treadTempC = 140 }).smokeRate, 0, "no smoke <15 kW")

		local p25 = solve({ fxN = 2500, slipVxMs = 10, treadTempC = 120 }).smokeRate
		local p40 = solve({ fxN = 4000, slipVxMs = 10, treadTempC = 120 }).smokeRate
		local p60 = solve({ fxN = 6000, slipVxMs = 10, treadTempC = 120 }).smokeRate
		ok(p25 > 0 and p40 > p25 and p60 > p40 and p60 <= 1, "smoke ramps 25->40->60 kW")

		local tCold = solve({ fxN = 4000, slipVxMs = 10, treadTempC = 30 }).smokeRate
		local tWarm = solve({ fxN = 4000, slipVxMs = 10, treadTempC = 100 }).smokeRate
		local tHot = solve({ fxN = 4000, slipVxMs = 10, treadTempC = 145 }).smokeRate
		ok(tWarm > tCold and tHot > tWarm, "smoke ramps monotonically with tread temperature")

		local dirt = solve({ fxN = 5000, slipVxMs = 12, treadTempC = 150, surfaceName = "Dirt" })
		eq(dirt.smokeRate, 0, "dirt suppresses asphalt burnout smoke")

		local expVal = 1 - math.exp(-1)
		for _, fps in { 20, 60, 240 } do
			local smoke, steps = 0, math.floor(0.25 * fps + 0.5)
			for _ = 1, steps do
				smoke = TF.stepSmokeLag(smoke, 1.0, 0.25 / steps, 0.25, 0.35)
			end
			near(smoke, expVal, 1e-6, "smoke thermal lag invariance @" .. tostring(fps) .. "Hz")
		end
	end)

	Harness.test("TireFeedback: skidmark clamping [0, 1] & loose/wet spray intensity", function()
		local below = solve({ fxN = 1000, slipVxMs = 2.5 })
		eq(below.skidmarkOpacity, 0, "no skidmark below 3 kW")
		eq(below.skidmarkWidthMeters, 0, "zero skidmark width when inactive")

		local mid = solve({ fxN = 2000, slipVxMs = 7.0, tireWidthM = 0.315 })
		ok(mid.skidmarkOpacity > 0 and mid.skidmarkOpacity < 1, "mid skidmark in (0, 1)")
		near(mid.skidmarkWidthMeters, 0.315, 1e-9, "skidmark width override")
		near(solve({ fxN = 50000, slipVxMs = 40 }).skidmarkOpacity, 1.0, 1e-9, "skidmark clamp")

		local dryA = solve({ vxMs = 25, slipVxMs = 8, surfaceName = "Asphalt" })
		eq(dryA.surfaceSprayIntensity, 0, "dry asphalt zero spray")
		eq(dryA.sprayKind, "None", "dry asphalt sprayKind None")
		eq(
			solve({ vxMs = 3.0, slipVxMs = 1.0, surfaceName = "Dirt" }).surfaceSprayIntensity,
			0,
			"slow"
		)

		local dirt = solve({ vxMs = 18.0, surfaceName = "Dirt" })
		local grav = solve({ vxMs = 1.0, slipVxMs = 10.0, surfaceName = "Gravel" })
		local wetA = solve({ vxMs = 22.0, wetness = 0.9, surfaceName = "Asphalt" })
		ok(dirt.surfaceSprayIntensity > 0, "dirt rolling emits dust")
		eq(dirt.sprayKind, "Dust", "dirt sprayKind Dust")
		ok(grav.surfaceSprayIntensity > 0.5, "gravel digging emits strong spray")
		eq(grav.sprayKind, "Gravel", "gravel sprayKind Gravel")
		ok(wetA.surfaceSprayIntensity > 0.4, "wet asphalt emits water spray")
		eq(wetA.sprayKind, "Water", "wet asphalt sprayKind Water")
	end)

	Harness.test("TireFeedback: rim sparks require flat (>0.85), rolling, hard surface", function()
		eq(solve({ vxMs = 20, flatRatio = 0.0 }).rimSparkIntensity, 0, "inflated zero sparks")
		eq(solve({ vxMs = 20, flatRatio = 0.85 }).rimSparkIntensity, 0, "flatRatio==0.85 boundary")
		eq(solve({ vxMs = 0, vyMs = 0, flatRatio = 1.0 }).rimSparkIntensity, 0, "flat parked")
		eq(solve({ vxMs = 2.5, flatRatio = 1.0 }).rimSparkIntensity, 0, "flat slow creep <3 m/s")

		local mid = solve({ vxMs = 15, flatRatio = 0.92 }).rimSparkIntensity
		local full = solve({ vxMs = 22, flatRatio = 1.0 }).rimSparkIntensity
		local conc =
			solve({ vxMs = 22, flatRatio = 1.0, surfaceName = "Concrete" }).rimSparkIntensity
		ok(mid > 0.3 and full > mid, "flat > 0.85 rolling on asphalt ramps sparks")
		near(full, 1.0, 1e-9, "full flat high-speed asphalt sparks == 1")
		near(conc, 1.0, 1e-9, "concrete sparks == 1")

		for _, soft in { "Dirt", "Grass", "Snow", "Sand", "Mud", "Water", "WoodPlanks" } do
			eq(solve({ vxMs = 25, flatRatio = 1.0, surfaceName = soft }).rimSparkIntensity, 0, soft)
		end

		local strike = solve({ vxMs = 16, flatRatio = 0, rimBottomedOut = true })
		ok(strike.rimSparkIntensity > 0.5, "rim strike triggers sparks on asphalt")
	end)

	Harness.test("TireFeedback: airborne zero outputs, NaN safety & hot-path perf", function()
		local airCases = {
			{
				grounded = false,
				normalLoadN = 5000,
				fxN = 4000,
				slipVxMs = 20,
				saturationU = 2,
				treadTempC = 150,
				flatRatio = 1,
				wetness = 1,
			},
			{ grounded = true, normalLoadN = 0, fxN = 4000, slipVxMs = 20, flatRatio = 1 },
			{ grounded = true, normalLoadN = -2000, fxN = 4000, slipVxMs = 20 },
		}
		for idx, case in airCases do
			local o, tag = solve(case), "air#" .. tostring(idx)
			eq(o.slipSpeedMs, 0, tag .. " slipSpeedMs")
			eq(o.slipPowerW, 0, tag .. " slipPowerW")
			eq(o.squealVolume, 0, tag .. " squealVolume")
			eq(o.squealPitchShift, 0, tag .. " squealPitchShift")
			eq(o.scrubVolume, 0, tag .. " scrubVolume")
			eq(o.smokeRate, 0, tag .. " smokeRate")
			eq(o.skidmarkOpacity, 0, tag .. " skidmarkOpacity")
			eq(o.skidmarkWidthMeters, 0, tag .. " skidmarkWidthMeters")
			eq(o.surfaceSprayIntensity, 0, tag .. " surfaceSprayIntensity")
			eq(o.sprayKind, "None", tag .. " sprayKind")
			eq(o.rimSparkIntensity, 0, tag .. " rimSparkIntensity")
		end

		local nan = 0 / 0
		local bad = solve({
			fxN = nan,
			fyN = math.huge,
			vxMs = -math.huge,
			vyMs = nan,
			slipVxMs = nan,
			slipVyMs = math.huge,
			saturationU = nan,
			treadTempC = nan,
			flatRatio = nan,
			wetness = nan,
			tireWidthM = nan,
		})
		fin(bad.slipSpeedMs, "NaN slipSpeedMs")
		fin(bad.slipPowerW, "NaN slipPowerW")
		fin(bad.squealVolume, "NaN squealVolume")
		fin(bad.squealPitchShift, "NaN squealPitchShift")
		fin(bad.smokeRate, "NaN smokeRate")
		fin(bad.skidmarkOpacity, "NaN skidmarkOpacity")
		fin(bad.skidmarkWidthMeters, "NaN skidmarkWidthMeters")
		fin(bad.surfaceSprayIntensity, "NaN surfaceSprayIntensity")
		fin(bad.rimSparkIntensity, "NaN rimSparkIntensity")
		ok(bad.skidmarkOpacity >= 0 and bad.skidmarkOpacity <= 1, "NaN skidmark clamped")
		fin(TF.stepSmokeLag(nan, nan, nan), "NaN stepSmokeLag")

		local inp = makeInput({
			fxN = 3300,
			fyN = 1800,
			vxMs = 18,
			slipVxMs = 12,
			slipVyMs = 4,
			saturationU = 1.4,
			treadTempC = 125,
			flatRatio = 0.9,
		})
		local out, sink = TF.newOutput(), 0
		local bench = Harness.benchmarkHotPath("TireFeedback4Corner", 5000, function()
			for _ = 1, 4 do
				TF.solveInto(CFG, inp, out)
				sink += out.slipPowerW + out.squealVolume + out.smokeRate + out.rimSparkIntensity
			end
		end, 0.05, 128)
		fin(sink, "hot-path sink")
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
	end)
end

return table.freeze(TireFeedbackTests)
