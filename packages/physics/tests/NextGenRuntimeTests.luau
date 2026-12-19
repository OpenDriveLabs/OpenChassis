--!strict
-- Headless Lune tests for the GTA VI Next-Gen runtime layer: all 4 NextGenPresets profiles,
-- 13-module coupled SI simulation, 20/60/120/240 Hz determinism, NaN safety, and 0 KB GC perf.

local P = require("../src")
local Aero, Brk, Diff, Ball = P.Aerodynamics, P.BrakeThermals, P.Differential, P.InertiaBallast
local MF61, Steer, Kin, Cat =
	P.MagicFormula61, P.SteeringAssist, P.SuspensionKinematics, P.TireCatalog
local Def, Env, Fb, Rlx, Thm =
	P.TireDeformation, P.TireEnveloping, P.TireFeedback, P.TireRelaxation, P.TireThermal
local dynRequire: (string) -> any = require :: any
local MOD_DIR = string.match(debug.info(1, "s"), "^(.*)[/\\]") or "."
local P_PATH = MOD_DIR .. "/../../core/src/Shared/Tunes/NextGenPresets.luau"
local function loadNextGenPresets(): any
	local fs, luau, tok = dynRequire("@lune/fs"), dynRequire("@lune/luau"), {}
	local env = {
		game = {
			GetService = function(_s: any, name: string): any
				assert(name == "ReplicatedStorage", "unexpected service: " .. name)
				return { OpenChassis = { Physics = tok } }
			end,
		},
		require = function(t: any): any
			assert(t == tok, "unexpected require in NextGenPresets")
			return P
		end,
	}
	return (luau.load(fs.readFile(P_PATH), { debugName = P_PATH, environment = env }) :: any)()
end
local function mkCmd(d: number, b: number, s: number, r: number): any
	local c: any = {}
	c.driveNm, c.brakePedal, c.handbrake, c.steer = d, b, 0, s
	c.rippleM, c.surface, c.wetness = r, "Asphalt", 0
	return c
end
local sAero: any, sStr: any, sCD: any, sAD: any, sBrk: any, sRot: any = {}, {}, {}, {}, {}, {}
local sKin: any, sEnv: any, sRx: any, sMf: any, sTh: any, sDef: any, sFb: any =
	{}, {}, {}, {}, {}, {}, {}
sAero.windForwardMs, sAero.windRightMs, sAero.airDensityKgM3 = 0, 0, Aero.AIR_DENSITY_ISA
sAero.slipstreamDragReduction, sAero.dirtyAirDownforceReduction = 0, 0
sAD.leftGrounded, sAD.rightGrounded, sStr.isKeyboard = true, true, false
sRot.ambientTempC, sEnv.centerHeightM, sEnv.sampleHalfSpanM = 20, 0, 0.07
sTh.ambientTempC, sTh.roadTempC, sTh.rimTempC, sRx.substeps = 20, 22, 25, 8

local function createRig(preset: any, v0: number): any
	local cal: any, ltO: any = {}, {}
	Ball.computeCalibrationInto(preset.massSpec, cal)
	Ball.solveLoadTransferInto(preset.massSpec, 0, 0, 0.55, ltO)
	local r0 = preset.tireCatalog.nominalRadiusM
	local w0, corners = v0 / r0, table.create(4)
	for i = 1, 4 do
		local ci: any, tO, dO = {}, Thm.newOutput(), Def.newOutput()
		tO.hotPressurePa = preset.tireThermal.coldPressurePa
		dO.effectiveRadiusMeters, dO.loadedRadiusMeters = r0, r0
		ci.isFront, ci.isLeft, ci.omega, ci.flat, ci.smoke = i <= 2, i % 2 == 1, w0, 0, 0
		ci.fx, ci.fy, ci.fz = 0, 0, cal.frontAxleLoadN * 0.5
		ci.rotorSt, ci.rotorO = Brk.createRotorState(20), Brk.createRotorOutput()
		ci.thSt, ci.thO, ci.defO, ci.kinO = Thm.createState(20, 0), tO, dO, Kin.newOutput()
		ci.envSt, ci.envO, ci.fbO = Env.createState(0), Env.newOutput(), Fb.newOutput()
		ci.rxSt, ci.rxO, ci.mfO = Rlx.createState(w0), Rlx.newOutput(), MF61.newOutput()
		corners[i] = ci
	end
	local rig: any = {}
	rig.preset, rig.corners, rig.massCal, rig.ltO = preset, corners, cal, ltO
	rig.vx, rig.vy, rig.yawRate, rig.ax, rig.ay = v0, 0, 0, 0, 0
	rig.aeroO, rig.steerSt = Aero.createOutput(), Steer.createState()
	rig.steerO, rig.cDiffO = Steer.createOutput(), Diff.createCenterOutput()
	rig.fDiffO, rig.rDiffO, rig.brkO =
		Diff.createAxleOutput(), Diff.createAxleOutput(), Brk.createAxleOutput()
	rig.driveNm, rig.fzC, rig.bumpM = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
	return rig
end
local function stepRig(rig: any, cmd: any, dt: number)
	local p, c, aO, bM = rig.preset, rig.corners, rig.aeroO, rig.bumpM
	local mass, speed = p.massSpec.totalMassKg, math.sqrt(rig.vx * rig.vx + rig.vy * rig.vy)
	local refH = p.aero.refRideHeightM
	local dfC = math.clamp(aO.totalDownforceN / 220000, 0, refH * 0.45)
	sAero.vForwardMs, sAero.vRightMs = rig.vx, rig.vy
	sAero.frontRideHeightM, sAero.rearRideHeightM = refH - dfC, refH - dfC * 0.9
	Aero.solveInto(p.aero, sAero, aO)
	Ball.solveLoadTransferInto(p.massSpec, rig.ax, rig.ay, 0.55, rig.ltO)
	local fDf, rDf = math.max(-aO.frontLiftN, 0) * 0.5, math.max(-aO.rearLiftN, 0) * 0.5
	rig.fzC[1], rig.fzC[2] = rig.ltO.flLoadN + fDf, rig.ltO.frLoadN + fDf
	rig.fzC[3], rig.fzC[4] = rig.ltO.rlLoadN + rDf, rig.ltO.rrLoadN + rDf
	sStr.rawSteerInput, sStr.vForwardMs, sStr.vRightMs = cmd.steer, rig.vx, rig.vy
	sStr.yawRateRadSec, sStr.frontLateralForceN = rig.yawRate, c[1].fy + c[2].fy
	local beta = math.atan2(rig.vy, math.max(math.abs(rig.vx), 1.5))
	sStr.frontSlipAngleRad = beta - rig.steerO.steerAngleRad
	sStr.frontLeftFxN, sStr.frontRightFxN = c[1].fx, c[2].fx
	Steer.stepInto(rig.steerSt, p.steeringAssist, sStr, dt, rig.steerO)
	local w1, w2, w3, w4 = c[1].omega, c[2].omega, c[3].omega, c[4].omega
	sCD.inputTorqueNm, sCD.frontAvgOmegaRadSec, sCD.rearAvgOmegaRadSec =
		cmd.driveNm, 0.5 * (w1 + w2), 0.5 * (w3 + w4)
	sCD.frontSlipRatio = 0.5 * (c[1].rxO.effectiveSlipX + c[2].rxO.effectiveSlipX)
	sCD.rearSlipRatio = 0.5 * (c[3].rxO.effectiveSlipX + c[4].rxO.effectiveSlipX)
	Diff.solveCenterInto(p.centerDiff, sCD, dt, rig.cDiffO)
	sAD.inputTorqueNm, sAD.leftOmegaRadSec, sAD.rightOmegaRadSec = rig.cDiffO.frontTorqueNm, w1, w2
	Diff.solveAxleInto(p.frontDiff, sAD, dt, rig.fDiffO)
	sAD.inputTorqueNm, sAD.leftOmegaRadSec, sAD.rightOmegaRadSec = rig.cDiffO.rearTorqueNm, w3, w4
	Diff.solveAxleInto(p.rearDiff, sAD, dt, rig.rDiffO)
	rig.driveNm[1], rig.driveNm[2] = rig.fDiffO.leftTorqueNm, rig.fDiffO.rightTorqueNm
	rig.driveNm[3], rig.driveNm[4] = rig.rDiffO.leftTorqueNm, rig.rDiffO.rightTorqueNm
	sBrk.brakePedal, sBrk.handbrakeInput = cmd.brakePedal, cmd.handbrake
	sBrk.brakingDecelMs2 = math.max(-rig.ax, 0)
	sBrk.frontFadeScale = 0.5 * (c[1].rotorO.fadeScale + c[2].rotorO.fadeScale)
	sBrk.rearFadeScale = 0.5 * (c[3].rotorO.fadeScale + c[4].rotorO.fadeScale)
	Brk.solveAxleBrakesInto(p.ebd, sBrk, rig.brkO)
	local catG = Cat.getSurfaceGripMultiplier(p.tireCatalog, cmd.surface)
	local halfF, sumFx, sumFy, sumMz =
		rig.massCal.frontAxleLoadN * 0.5, aO.fxN, aO.fyN, aO.yawMomentNm
	for i = 1, 4 do
		bM[i] = math.clamp((rig.fzC[i] - halfF) / 55000, -0.08, 0.1)
	end
	sRot.vehicleSpeedMs, sTh.speedMs, sTh.waterDepthM = speed, speed, cmd.wetness * 0.005
	sTh.coldPressurePa, sFb.wetness = p.tireThermal.coldPressurePa, cmd.wetness
	sFb.surfaceName, sFb.tireWidthM = cmd.surface, p.tireCatalog.sectionWidthM
	for i = 1, 4 do
		local ci, opp, fz = c[i], if i % 2 == 1 then i + 1 else i - 1, rig.fzC[i]
		local isF, dO, tO, rO = ci.isFront, ci.defO, ci.thO, ci.rotorO
		local cBrk = if isF then rig.brkO.frontWheelTorqueNm else rig.brkO.rearWheelTorqueNm
		sRot.commandedTorqueNm, sRot.wheelOmegaRadSec = cBrk, ci.omega
		Brk.stepRotorInto(ci.rotorSt, if isF then p.frontRotor else p.rearRotor, sRot, dt, rO)
		sKin.travelMeters, sKin.oppositeTravelMeters, sKin.isLeft = bM[i], bM[opp], ci.isLeft
		sKin.lateralForceN, sKin.longitudinalForceN = ci.fy, ci.fx
		Kin.solveCornerInto(if isF then p.frontKinematics else p.rearKinematics, sKin, ci.kinO)
		sEnv.leadingHeightM, sEnv.trailingHeightM = cmd.rippleM, -cmd.rippleM
		sEnv.normalLoadN, sEnv.longitudinalSpeedMs = fz, rig.vx
		Env.stepInto(p.tireEnveloping, ci.envSt, sEnv, dt, ci.envO)
		local sA = (if isF then rig.steerO.steerAngleRad else 0) + ci.kinO.chassisToeRad
		local cs, sn = math.cos(sA), math.sin(sA)
		local yO = if isF then rig.massCal.frontAxleToCgM else -rig.massCal.cgToRearAxleM
		local mir = if ci.isLeft then 1 else -1
		local vxC, vyC = rig.vx - rig.yawRate * 0.8 * mir, rig.vy + rig.yawRate * yO
		local vL, vR = vxC * cs + vyC * sn, -vxC * sn + vyC * cs
		local mu = math.max(0.05, catG * tO.totalGripMultiplier * dO.gripScale)
		sRx.vx, sRx.vy, sRx.fz, sRx.muScale, sRx.crrScale = vL, vR, fz, mu, dO.rollingDragScale
		sRx.driveTorque, sRx.brakeTorque = rig.driveNm[i], rO.effectiveTorqueNm
		Rlx.stepWheelInto(p.tireRelaxation, ci.rxSt, sRx, dt, ci.rxO)
		ci.omega = ci.rxO.omega
		local alpha, absV = math.atan(-ci.rxO.effectiveSlipY), math.abs(vL)
		sMf.fz, sMf.kappa, sMf.alpha = fz, ci.rxO.effectiveSlipX, alpha * mir
		sMf.gamma, sMf.vx, sMf.pressurePa = ci.kinO.camberRad, absV, tO.hotPressurePa
		MF61.solveInto(p.mf61, sMf, ci.mfO)
		local hi = Rlx.smoothstep(1, 3, absV)
		local fx = ci.rxO.fx + (ci.mfO.fx * mu - ci.rxO.fx) * hi
		local fy = ci.rxO.fy + (ci.mfO.fy * mir * mu * dO.corneringStiffnessScale - ci.rxO.fy) * hi
		ci.fx, ci.fy, ci.fz = fx, fy, fz
		local sVx = vL - ci.omega * dO.effectiveRadiusMeters
		sTh.fxN, sTh.fyN, sTh.slipVelXMs, sTh.slipVelYMs, sTh.normalLoadN = fx, fy, sVx, vR, fz
		Thm.stepInto(p.tireThermal, ci.thSt, sTh, dt, tO)
		sDef.normalLoadN, sDef.lateralForceN, sDef.longitudinalForceN = fz, fy, fx
		sDef.inflationPressurePa, sDef.flatRatio = tO.hotPressurePa, ci.flat
		Def.solveInto(p.tireDeformation, sDef, dO)
		sFb.grounded, sFb.normalLoadN, sFb.fxN, sFb.fyN = fz > 0, fz, fx, fy
		sFb.vxMs, sFb.vyMs, sFb.slipVxMs, sFb.slipVyMs = vL, vR, sVx, vR
		sFb.saturationU, sFb.treadTempC = ci.rxO.maxSaturation, tO.treadTempC
		sFb.flatRatio, sFb.rimBottomedOut = ci.flat, dO.rimBottomedOut
		Fb.solveInto(p.tireFeedback, sFb, ci.fbO)
		ci.smoke = Fb.stepSmokeLag(ci.smoke, ci.fbO.smokeRate, dt)
		local cFx, cFy = fx * cs - fy * sn, fx * sn + fy * cs
		sumFx, sumFy, sumMz = sumFx + cFx, sumFy + cFy, sumMz + cFy * yO
	end
	if dt - dt == 0 and dt > 0 then
		rig.ax, rig.ay = sumFx / mass, sumFy / mass
		rig.vx = math.clamp(rig.vx + rig.ax * dt, -40, 120)
		rig.vy = math.clamp(rig.vy + rig.ay * dt, -25, 25)
		rig.yawRate = math.clamp(rig.yawRate + (sumMz / rig.massCal.izzKgm2) * dt, -4, 4)
	end
end

local NextGenRuntimeTests = {}
function NextGenRuntimeTests.register(Harness: any)
	local near, ok, eq, fin =
		Harness.assertNear, Harness.assertTrue, Harness.assertEqual, Harness.assertFinite
	local NextGenPresets = loadNextGenPresets()
	Harness.test("NextGenPresets: all 4 frozen GTA VI profiles & physical contracts", function()
		ok(table.isfrozen(NextGenPresets) and table.isfrozen(NextGenPresets.PRESETS), "frozen")
		ok(#NextGenPresets.list() == 4 and NextGenPresets.tryGet("Unknown") == nil, "list+tryGet")
		eq(NextGenPresets.get("Unknown").id, "Default", "fallback Default")
		local def, sgt = NextGenPresets.get("Default"), NextGenPresets.get("SedanGT")
		local gtr, off = NextGenPresets.get("SportsGT"), NextGenPresets.get("OffRoad4x4")
		for _, p in { def, sgt, gtr, off } do
			ok(table.isfrozen(p) and table.isfrozen(p.aero) and table.isfrozen(p.mf61), p.id)
			ok(table.isfrozen(p.frontDiff) and table.isfrozen(p.frontRotor), p.id .. " subfrozen")
		end
		ok(def.tireModel == "Pacejka" and def.tireCatalog.id == "Street", "Default Pacejka+Street")
		ok(def.frontKinematics.suspensionType == "DoubleWishbone", "Default DW front")
		ok(def.rearKinematics.suspensionType == "MultiLink", "Default ML rear")
		ok(def.thermalGripAuthority < 0.25, "Default safe authority")
		ok(sgt.tireModel == "MF61" and sgt.tireCatalog.id == "Sport", "SedanGT MF61+Sport")
		eq(sgt.rearDiff.diffType, "Torsen", "SedanGT Torsen")
		ok(gtr.tireModel == "MF61" and gtr.tireCatalog.id == "SemiSlick", "SportsGT MF61+SemiSlick")
		ok(gtr.aero.clAFront < -1 and gtr.aero.clARear < -1.5, "SportsGT GTTrack DF")
		ok(gtr.rearDiff.diffType == "ClutchLSD" and gtr.frontRotor.optimalMaxC >= 850, "GT LSD+CCB")
		ok(off.frontKinematics.suspensionType == "SolidAxle", "OffRoad SolidAxle F")
		ok(off.rearKinematics.suspensionType == "SolidAxle", "OffRoad SolidAxle R")
		ok(off.tireCatalog.id == "OffRoadMud" and off.rearDiff.diffType == "Locked", "OffRoad spec")
		local mudOff = Cat.getSurfaceGripMultiplier(off.tireCatalog, "Mud")
		ok(mudOff > Cat.getSurfaceGripMultiplier(gtr.tireCatalog, "Mud"), "Mud > SemiSlick")
	end)

	Harness.test("NextGenRuntime: 13-module coupled launch->aero->brake->corner->flat", function()
		local rig, cmd = createRig(NextGenPresets.get("SportsGT"), 0), mkCmd(3600, 0, 0, 0)
		local c1, c3, dn = rig.corners[1], rig.corners[3], rig.driveNm
		for _ = 1, 90 do
			stepRig(rig, cmd, 1 / 60)
			near(dn[1] + dn[2] + dn[3] + dn[4], 3600, 1e-6, "diff conserve")
		end
		ok(rig.vx > 8 and c3.fx > 1000 and c3.defO.longitudinalWindup > 0.05, "launch Fx+windup")
		near(c1.fy + rig.corners[2].fy, 0, 1e-6, "MF61 straight L/R lateral symmetry")
		rig.vx, cmd.driveNm, cmd.rippleM = 65, 600, 0.03
		for i = 1, 4 do
			rig.corners[i].omega = 65 / rig.preset.tireCatalog.nominalRadiusM
			rig.corners[i].rxSt.omega = rig.corners[i].omega
		end
		for _ = 1, 30 do
			stepRig(rig, cmd, 1 / 60)
		end
		local aO = rig.aeroO
		ok(aO.totalDownforceN > 6000 and aO.frontGroundEffectGain > 1, "GTTrack DF+GE")
		ok(c1.envO.slopeEff > 0, "TireEnveloping detects ripple")
		cmd.driveNm, cmd.brakePedal, cmd.rippleM = 0, 1.0, 0
		for _ = 1, 180 do
			stepRig(rig, cmd, 1 / 60)
		end
		ok(rig.brkO.frontBias > Brk.computeEbdFrontBias(rig.preset.ebd, 0) + 0.04, "EBD shift")
		ok(c1.rotorO.temperatureC > 100, "hard braking heats rotors")
		ok(rig.ltO.frontAxleLoadN > rig.massCal.frontAxleLoadN + 1000, "forward load transfer")
		rig.vx, rig.vy, rig.yawRate = 28, -3.5, 0.45
		c3.omega, rig.corners[4].omega = 95, 78
		cmd.driveNm, cmd.brakePedal, cmd.steer = 2800, 0, 0.75
		local maxSq, maxLat, maxLk, maxMz, startT = 0, 0, 0, 0, c1.thO.treadTempC
		for _ = 1, 180 do
			stepRig(rig, cmd, 1 / 60)
			maxSq = math.max(maxSq, c1.fbO.squealVolume, c3.fbO.squealVolume)
			maxLat = math.max(maxLat, math.abs(c1.defO.lateralFlex))
			maxLk = math.max(maxLk, math.abs(rig.rDiffO.lockingTorqueNm))
			maxMz = math.max(maxMz, math.abs(rig.steerO.aligningTorqueNm))
		end
		ok(maxLk > 50 and maxMz > 5, "ClutchLSD + SteeringAssist Mz active")
		ok(c1.thO.treadTempC > startT + 5, "cornering warms tread")
		ok(c1.thO.hotPressurePa > rig.preset.tireThermal.coldPressurePa, "hot pressure rises")
		ok(maxLat > 0.1 and maxSq > 0.2, "cornering deform + squeal")
		rig.vx, rig.vy, rig.yawRate, cmd.steer, cmd.driveNm = 20, 0, 0, 0, 400
		c1.flat = 1.0
		stepRig(rig, cmd, 1 / 60)
		ok(c1.defO.rimBottomedOut and c1.fbO.rimSparkIntensity > 0.5, "flat rim bottom + sparks")
		ok(c1.defO.gripScale < 0.5 and c1.defO.rollingDragScale >= 15, "flat grip/drag")
		local rev, rCmd = createRig(NextGenPresets.get("SedanGT"), -6), mkCmd(-1200, 0, 0, 0)
		for _ = 1, 5 do
			stepRig(rev, rCmd, 1 / 60)
		end
		ok(rev.vx < -6 and rev.corners[3].fx < -500 and rev.corners[3].mfO.fx < -500, "MF61 rev Fx")
	end)
	Harness.test("NextGenRuntime: 20/60/120/240 Hz determinism, NaN safety & 0 KB GC", function()
		local preset, cmd = NextGenPresets.get("SedanGT"), mkCmd(1200, 0.2, 0.35, 0.01)
		local vR, rR, tR = {}, {}, {}
		for idx, hz in { 20, 60, 120, 240 } do
			local r = createRig(preset, 18)
			for _ = 1, hz do
				stepRig(r, cmd, 1 / hz)
			end
			local rc1 = r.corners[1]
			vR[idx], rR[idx], tR[idx] = r.vx, rc1.rotorO.temperatureC, rc1.thO.treadTempC
		end
		for i = 2, 4 do
			near(vR[1], vR[i], 0.35, "speed FPS invariant")
			near(rR[1], rR[i], 2.0, "rotor temp FPS invariant")
			near(tR[1], tR[i], 1.5, "tread temp FPS invariant")
		end
		local dA, dB = createRig(preset, 18), createRig(preset, 18)
		for _ = 1, 60 do
			stepRig(dA, cmd, 1 / 60)
			stepRig(dB, cmd, 1 / 60)
		end
		ok(dA.vx == dB.vx and dA.corners[1].thO.treadTempC == dB.corners[1].thO.treadTempC, "det")
		local nan, badRig = 0 / 0, createRig(preset, 15)
		local badCmd = mkCmd(nan, math.huge, nan, nan)
		badCmd.handbrake, badCmd.wetness = -math.huge, nan
		stepRig(badRig, badCmd, 0)
		stepRig(badRig, badCmd, -0.05)
		stepRig(badRig, badCmd, 1 / 60)
		local bC = badRig.corners[1]
		fin(badRig.vx + badRig.aeroO.fxN + bC.thO.treadTempC + bC.fbO.rimSparkIntensity, "NaN safe")
		local perfRig, sink = createRig(NextGenPresets.get("SportsGT"), 25), 0
		local bench = Harness.benchmarkHotPath("NextGen13Module4Corner", 2000, function()
			stepRig(perfRig, cmd, 1 / 60)
			local c1 = perfRig.corners[1]
			sink += perfRig.aeroO.totalDownforceN + c1.defO.contactFlatten + c1.fbO.squealVolume
		end, 0.25, 0)
		fin(sink, "perf sink")
		eq(bench.gcDeltaKb, 0, "strict 0 KB hot-path GC delta")
		local fmt = "[BENCH] %s: p95=%.5f ms gcDelta=%.2f KB"
		print(string.format(fmt, bench.label, bench.p95Ms, bench.gcDeltaKb))
	end)
end
return table.freeze(NextGenRuntimeTests)
