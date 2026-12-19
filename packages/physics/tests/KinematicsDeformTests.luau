--!strict

local SuspensionKinematics = require("../src/SuspensionKinematics")
local TireDeformation = require("../src/TireDeformation")

local SK = SuspensionKinematics
local TD = TireDeformation

local KinematicsDeformTests = {}

local function kIn(
	travelM: number,
	oppM: number,
	isLeft: boolean,
	fyN: number?,
	fxN: number?
): SuspensionKinematics.KinematicsInput
	return {
		travelMeters = travelM,
		oppositeTravelMeters = oppM,
		isLeft = isLeft,
		lateralForceN = fyN or 0,
		longitudinalForceN = fxN or 0,
	}
end

local function dIn(
	fzN: number,
	fyN: number?,
	fxN: number?,
	pPa: number?,
	flat: number?
): TireDeformation.DeformationInput
	return {
		normalLoadN = fzN,
		lateralForceN = fyN or 0,
		longitudinalForceN = fxN or 0,
		inflationPressurePa = pPa or 220000,
		flatRatio = flat or 0,
	}
end

function KinematicsDeformTests.register(Harness: any)
	local near = Harness.assertNear
	local ok = Harness.assertTrue
	local eq = Harness.assertEqual
	local fin = Harness.assertFinite

	Harness.test("SuspensionKinematics: DoubleWishbone, MacPherson, MultiLink curves", function()
		local dw = SK.PRESETS.DoubleWishbone
		local dw0 = SK.solveCorner(dw, kIn(0, 0, true, 0, -4000))
		local dwB = SK.solveCorner(dw, kIn(0.06, 0.06, true, 0, -4000))
		local dwD = SK.solveCorner(dw, kIn(-0.05, -0.05, true, 0, 0))
		near(dw0.camberRad, dw.staticCamberRad, 1e-9, "DW zero camber")
		ok(dwB.camberRad < dw0.camberRad, "DW negative camber gain in bump")
		ok(dwD.camberRad > dw0.camberRad, "DW camber gain relaxes in droop")
		ok(dwB.progressiveSpringFactor > 1.0, "DW progressive spring in bump")
		ok(dwB.motionRatio > dw0.motionRatio, "DW rising MR in bump")
		local expAntiDive = dw.antiDiveTanDesign * (dw.wheelbaseM / dw.cgHeightM) * dw.brakeShare
		near(dw0.antiDiveRatio, expAntiDive, 1e-9, "DW anti-dive formula")
		ok(dw0.antiPitchForceN > 0, "DW braking anti-dive lifts body")
		ok(dwB.trackScrubMeters ~= 0, "DW arc track scrub non-zero")

		local mp = SK.PRESETS.MacPherson
		local mpS = SK.solveCorner(mp, kIn(0.03, 0.03, true))
		local mpD = SK.solveCorner(mp, kIn(0.12, 0.12, true))
		local mpLow = SK.solveCorner(mp, kIn(0.05, 0.05, true))
		local sSmall = (mpS.camberRad - mp.staticCamberRad) / 0.03
		local sDeep = (mpD.camberRad - mp.staticCamberRad) / 0.12
		ok(sSmall < 0, "MacPherson initial negative camber gain")
		ok(sDeep > sSmall, "MacPherson camber gain degrades in deep bump")
		ok(mpLow.rollCenterHeightM < 0, "MacPherson RC drops below ground when lowered")

		local ml = SK.PRESETS.MultiLink
		local ml0 = SK.solveCorner(ml, kIn(0, 0, true, 0, 0))
		local mlB = SK.solveCorner(ml, kIn(0.05, 0.05, true, 0, 0))
		local mlF = SK.solveCorner(ml, kIn(0, 0, true, 4000, 0))
		ok(mlB.toeRad > ml0.toeRad, "MultiLink bump toe-in")
		ok(mlF.toeRad > ml0.toeRad, "MultiLink lateral compliance toe-in")
	end)

	Harness.test("SuspensionKinematics: SolidAxle cross-coupling, Panhard & 2-DOF step", function()
		local sa = SK.PRESETS.SolidAxle
		local hL = SK.solveCorner(sa, kIn(0.08, 0.08, true, 0, 5000))
		local hR = SK.solveCorner(sa, kIn(0.08, 0.08, false, 0, 5000))
		near(hL.camberRad, sa.staticCamberRad, 1e-9, "SA pure heave zero camber L")
		near(hR.camberRad, sa.staticCamberRad, 1e-9, "SA pure heave zero camber R")
		near(hL.axleRollRad, 0, 1e-9, "SA pure heave zero axle roll")
		ok(hL.lateralOffsetMeters > 0, "SA Panhard lateral shift under heave")
		near(hL.lateralOffsetMeters, hR.lateralOffsetMeters, 1e-9, "SA Panhard equal shift")
		near(hL.trackScrubMeters + hR.trackScrubMeters, 0, 1e-9, "SA constant track width")
		ok(hL.antiSquatRatio > 0.5, "SA high anti-squat")

		local aL = SK.solveCorner(sa, kIn(0.08, -0.02, true))
		local aR = SK.solveCorner(sa, kIn(-0.02, 0.08, false))
		near(aL.axleRollRad, math.atan2(0.10, sa.trackWidthM), 1e-9, "SA axle roll angle")
		near(aL.chassisCamberRad, aR.chassisCamberRad, 1e-9, "SA parallel wheels on beam")
		near(aL.chassisToeRad, aR.chassisToeRad, 1e-9, "SA roll steer couples both wheels")

		local kInd = SK.computeRollStiffnessNmRad(SK.PRESETS.DoubleWishbone, 30000, 0)
		local kSa = SK.computeRollStiffnessNmRad(sa, 30000, 0)
		ok(kSa < kInd, "SA narrower spring spacing reduces roll stiffness")

		local st: SuspensionKinematics.SolidAxleState = {
			centerHeightM = 0.35,
			centerVelMs = 0,
			rollAngleRad = 0,
			rollVelRadSec = 0,
		}
		local p: SuspensionKinematics.SolidAxleParams = {
			massKg = 90,
			rollInertiaKgm2 = 22,
			trackWidthM = 1.62,
			springSpacingM = 1.12,
			gravityMs2 = 9.80665,
		}
		local zL, zR = SK.stepSolidAxle(st, p, 3000, 1000, 2000, 2000, 1 / 60)
		ok(zL > zR, "SA asymmetric load lifts left side above right")
		ok(st.rollAngleRad < 0, "SA roll angle tilts right-side down")

		local z0L, z0R = SK.stepSolidAxle(st, p, 0 / 0, 0 / 0, 0 / 0, 0 / 0, 0)
		fin(z0L, "SA dt=0 finite L")
		fin(z0R, "SA dt=0 finite R")
	end)

	Harness.test("TireDeformation: Sedan reference, rim bottom-out & zero-load", function()
		local cfg = TD.PRESETS.Sedan
		local nom = TD.solve(cfg, dIn(4850, 0, 0, 220000, 0))
		local expDelta = 4850 / 280835
		near(nom.deltaZMeters, expDelta, 1e-6, "Sedan 4850N delta_z (~17.3 mm)")
		near(nom.effectiveRadiusMeters, cfg.unloadedRadiusM - expDelta / 3, 1e-6, "Re = R0 - d/3")
		near(nom.contactHalfLengthMeters, 0.070, 0.002, "Sedan patch half-length a ~ 0.07 m")
		eq(nom.rimBottomedOut, false, "Nominal load below rim strike")
		ok(nom.contactFlatten > 0 and nom.contactFlatten < 1, "Normalized flatten in (0,1)")
		ok(nom.sidewallBulge > 0 and nom.sidewallBulge < 1, "Normalized bulge in (0,1)")

		local hit = TD.solve(cfg, dIn(500000, 20000, 20000, 220000, 0))
		local maxDelta = (cfg.unloadedRadiusM - cfg.rimRadiusM) - cfg.rimRubberThicknessM
		eq(hit.rimBottomedOut, true, "Extreme impact engages rim strike")
		near(hit.deltaZMeters, maxDelta, 1e-9, "Clamped at rim bottom-out")
		ok(hit.loadedRadiusMeters >= cfg.rimRadiusM + cfg.rimRubberThicknessM - 1e-9, "Rim guard")
		ok(hit.verticalStiffnessNm > cfg.verticalStiffnessNm * 10, "Steel rim stiffness spike")
		ok(hit.contactFlatten <= 1 and hit.sidewallBulge <= 1, "Driver [0,1] clamp")
		ok(math.abs(hit.lateralFlex) <= 1 and math.abs(hit.longitudinalWindup) <= 1, "Shear clamp")

		local air = TD.solve(cfg, dIn(0, 3000, 3000, 220000, 0))
		eq(air.deltaZMeters, 0, "Zero load deltaZ")
		eq(air.contactHalfLengthMeters, 0, "Zero load contact patch")
		eq(air.deltaYMeters, 0, "Zero load lateral shear")
		eq(air.windupRad, 0, "Zero load windup")
		eq(air.contactFlatten, 0, "Zero load flatten")
	end)

	Harness.test("TireDeformation: pressure dependence and flat-tire collapse", function()
		local cfg = TD.PRESETS.Sedan
		local lowP = TD.solve(cfg, dIn(4850, 2500, 2000, 150000, 0))
		local nomP = TD.solve(cfg, dIn(4850, 2500, 2000, 220000, 0))
		local hiP = TD.solve(cfg, dIn(4850, 2500, 2000, 300000, 0))
		ok(lowP.verticalStiffnessNm < nomP.verticalStiffnessNm, "Kz rises 150->220 kPa")
		ok(nomP.verticalStiffnessNm < hiP.verticalStiffnessNm, "Kz rises 220->300 kPa")
		ok(lowP.deltaZMeters > nomP.deltaZMeters and nomP.deltaZMeters > hiP.deltaZMeters, "deltaZ")
		ok(lowP.contactHalfLengthMeters > hiP.contactHalfLengthMeters, "Patch shrinks with p")
		ok(math.abs(lowP.deltaYMeters) > math.abs(hiP.deltaYMeters), "Lower p more lateral flex")
		ok(lowP.sidewallBulge > hiP.sidewallBulge, "Lower p more sidewall bulge")

		local airOk = TD.solve(cfg, dIn(0, 0, 0, 220000, 0))
		local airFlat = TD.solve(cfg, dIn(0, 0, 0, 220000, 1))
		ok(airFlat.verticalStiffnessNm < airOk.verticalStiffnessNm * 0.05, "Flat collapses Kz >95%")

		local loadFlat = TD.solve(cfg, dIn(4850, 1000, 1000, 220000, 1))
		eq(loadFlat.rimBottomedOut, true, "Flat tire drops onto rim under load")
		ok(loadFlat.effectiveRadiusMeters <= cfg.rimRadiusM + 0.03, "Flat Re near rim radius")
		ok(loadFlat.gripScale < 0.5, "Flat grip drop")
		ok(loadFlat.rollingDragScale >= 15, "Flat rolling drag spike")
		ok(loadFlat.corneringStiffnessScale <= 0.2, "Flat cornering stiffness collapse")

		-- Verify Sport and OffRoad presets produce distinct physical deflections
		local sp = TD.solve(TD.PRESETS.Sport, dIn(4850, 0, 0, 250000, 0))
		local off = TD.solve(TD.PRESETS.OffRoad, dIn(4850, 0, 0, 240000, 0))
		ok(off.deltaZMeters > sp.deltaZMeters, "OffRoad softer than Sport low-profile")
	end)

	Harness.test("Symmetry (left vs right wheel) and NaN/negative-load guards", function()
		for _, preset in { SK.PRESETS.DoubleWishbone, SK.PRESETS.MacPherson, SK.PRESETS.MultiLink } do
			local l = SK.solveCorner(preset, kIn(0.05, 0.05, true, 3000, -2000))
			local r = SK.solveCorner(preset, kIn(0.05, 0.05, false, -3000, -2000))
			near(l.camberRad, r.camberRad, 1e-9, preset.suspensionType .. " L/R camber")
			near(
				l.chassisCamberRad,
				-r.chassisCamberRad,
				1e-9,
				preset.suspensionType .. " chCamber"
			)
			near(l.toeRad, r.toeRad, 1e-9, preset.suspensionType .. " L/R toe")
			near(l.chassisToeRad, -r.chassisToeRad, 1e-9, preset.suspensionType .. " chToe")
			near(
				l.lateralOffsetMeters,
				-r.lateralOffsetMeters,
				1e-9,
				preset.suspensionType .. " lat"
			)
		end

		local sa = SK.PRESETS.SolidAxle
		local saL = SK.solveCorner(sa, kIn(0.06, -0.02, true))
		local saR = SK.solveCorner(sa, kIn(0.06, -0.02, false))
		near(saL.camberRad, saR.camberRad, 1e-9, "SA mirrored intrinsic camber")
		near(saL.chassisCamberRad, -saR.chassisCamberRad, 1e-9, "SA mirrored chassisCamber")
		near(saL.axleRollRad, -saR.axleRollRad, 1e-9, "SA mirrored axleRoll")

		local cfg = TD.PRESETS.Sedan
		local dPos = TD.solve(cfg, dIn(4500, 3200, 2800, 220000, 0))
		local dNeg = TD.solve(cfg, dIn(4500, -3200, -2800, 220000, 0))
		near(dPos.deltaZMeters, dNeg.deltaZMeters, 1e-9, "Tire vertical sign invariance")
		near(dPos.deltaYMeters, -dNeg.deltaYMeters, 1e-9, "Tire lateral shear mirror")
		near(dPos.lateralFlex, -dNeg.lateralFlex, 1e-9, "Tire lateralFlex mirror")
		near(dPos.windupRad, -dNeg.windupRad, 1e-9, "Tire windup mirror")

		local nan = 0 / 0
		local kBad =
			SK.solveCorner(SK.PRESETS.MultiLink, kIn(nan, math.huge, true, -math.huge, nan))
		fin(kBad.camberRad, "Kinematics NaN camber")
		fin(kBad.toeRad, "Kinematics NaN toe")
		fin(kBad.rollCenterHeightM, "Kinematics NaN RC")
		fin(kBad.progressiveSpringFactor, "Kinematics NaN progressive")
		fin(kBad.antiPitchForceN, "Kinematics NaN antiPitch")

		local dBad = TD.solve(cfg, dIn(nan, math.huge, -math.huge, nan, nan))
		fin(dBad.deltaZMeters, "Deform NaN deltaZ")
		fin(dBad.contactHalfLengthMeters, "Deform NaN patch")
		fin(dBad.lateralFlex, "Deform NaN lateralFlex")
		fin(dBad.longitudinalWindup, "Deform NaN windup")

		local dNegF = TD.solve(cfg, dIn(-5000, 1000, 1000, -100000, -2))
		eq(dNegF.deltaZMeters, 0, "Negative Fz clamps deltaZ to 0")
		eq(dNegF.flatRatio, 0, "Negative flatRatio clamps to 0")
	end)

	Harness.test("HotPath Perf: 5,000 x 4-corner Kinematics + Deform zero-alloc", function()
		local kCfg, dCfg = SK.PRESETS.DoubleWishbone, TD.PRESETS.Sedan
		local ki, di = kIn(0.04, 0.02, true, 2500, -1800), dIn(4850, 2500, -1800, 220000, 0)
		local ko, dout = SK.newOutput(), TD.newOutput()
		local sink = 0
		local bench = Harness.benchmarkHotPath("KinematicsDeform4Corner", 5000, function()
			for _ = 1, 4 do
				SK.solveCornerInto(kCfg, ki, ko)
				TD.solveInto(dCfg, di, dout)
				sink += ko.camberRad + dout.deltaZMeters + dout.contactFlatten
			end
		end, 0.05, 128)
		fin(sink, "hot-path benchmark sink")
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

return table.freeze(KinematicsDeformTests)
