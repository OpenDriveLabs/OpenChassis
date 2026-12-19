--!strict
-- Live GTA VI Next-Gen physics orchestrator (zero hot-path allocations): Differential, BrakeThermals,
-- Aerodynamics, SuspensionKinematics, TireThermal/Deformation/Enveloping/Feedback, TireCatalog, MF61.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local P = require(ReplicatedStorage.OpenChassis.Physics)
local Aero, Brk, Diff, MF61 = P.Aerodynamics, P.BrakeThermals, P.Differential, P.MagicFormula61
local Pac, SMap, Kin, Cat = P.PacejkaTire, P.SurfaceMap, P.SuspensionKinematics, P.TireCatalog
local Def, Env, Fb, Rlx = P.TireDeformation, P.TireEnveloping, P.TireFeedback, P.TireRelaxation
local Thm, Units, Contact = P.TireThermal, P.Units, P.WheelContact
local DriveTypes = require("./DriveTypes")
local NextGenPresets = require("../Shared/Tunes/NextGenPresets")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")
local Types = require("../Shared/Types")

type Sus = SuspensionRuntime.SuspensionState
type Pr = NextGenPresets.NextGenPreset
type Drv = DriveTypes.DriveState
type Tun = TuneTypes.VehicleTune
type Pt = P.PowertrainOutput
export type NextGenCornerState = {
	flatRatio: number,
	fxN: number,
	fyN: number,
	rotorState: P.RotorThermalState,
	rotorOut: P.RotorStepOutput,
	thermalState: P.ThermalState,
	thermalOut: P.ThermalOutput,
	deformOut: P.DeformationOutput,
	envelopingState: P.EnvelopingState,
	feedbackOut: P.FeedbackOutput,
	relaxState: P.RelaxationState,
}
export type NextGenState = {
	preset: Pr,
	corners: { NextGenCornerState },
	cornersByName: { [string]: NextGenCornerState },
	deformByName: { [string]: P.DeformationOutput },
	feedbackByName: { [string]: P.FeedbackOutput },
	aeroOut: P.AeroOutput,
}
type CS = NextGenCornerState
type St = NextGenState

local cDI: any, aDI: any, rI: any, abI: any, kI: any, aI: any = {}, {}, {}, {}, {}, {}
local tI: any, dI: any, eI: any, fI: any, pI: any, oP: any = {}, {}, {}, {}, {}, {}
local rxI: any, mfI: any, ctx: any = {}, {}, {}
local rxO, mfO, kO, eO = Rlx.newOutput(), MF61.newOutput(), Kin.newOutput(), Env.newOutput()
local cDO, aDO, abO = Diff.createCenterOutput(), Diff.createAxleOutput(), Brk.createAxleOutput()
local drvA: { [string]: number }, bmpA: { [string]: number } = {}, {}
local sO: P.ResolvedSurfaceGrip = { gripScale = 1, stiffnessScale = 1, rollingScale = 1 }
local kF, kM = Units.FORCE_N_TO_ROBLOX, Units.METERS_PER_STUD
aI.windForwardMs, aI.windRightMs, aI.slipstreamDragReduction = 0, 0, 0
local M = {}

local function toSurf(m: string): string
	return if m == "Pavement" or m == "Cobblestone"
		then "Concrete"
		elseif m == "Pebble" or m == "Rock" or m == "Basalt" then "Gravel"
		elseif m == "Ground" or m == "Grass" or m == "LeafyGrass" then "Dirt"
		else (if m == "Glacier" then "Ice" else m)
end
local function splitAxle(ngS: St, sus: Sus, isF: boolean, tAx: number, dt: number)
	local cl = if isF then sus.frontLeft else sus.rearLeft
	local cr = if isF then sus.frontRight else sus.rearRight
	if cl and cr then
		aDI.inputTorqueNm, aDI.leftOmegaRadSec = tAx, cl.wheelOmegaRadSec
		aDI.rightOmegaRadSec = cr.wheelOmegaRadSec
		aDI.leftGrounded = cl.output.grounded and cl.output.normalForceN > 0
		aDI.rightGrounded = cr.output.grounded and cr.output.normalForceN > 0
		Diff.solveAxleInto(if isF then ngS.preset.frontDiff else ngS.preset.rearDiff, aDI, dt, aDO)
		drvA[cl.name] = if cl.driven then aDO.leftTorqueNm else 0
		drvA[cr.name] = if cr.driven then aDO.rightTorqueNm else 0
	else
		local share = tAx / math.max(if isF then sus.frontCount else sus.rearCount, 1)
		for _, c in sus.corners do
			drvA[c.name] = if c.isFront == isF and c.driven then share else drvA[c.name]
		end
	end
end
local function solveTire(ng: CS, c: SuspensionRuntime.WheelCornerState, p: Pr, t: Tun, dt: number)
	local dO, tO, mat = ng.deformOut, ng.thermalOut, c.hitMaterial.Name
	local g, fz, vL, vR, drv = ctx.g, ctx.fz, ctx.vL, ctx.vR, drvA[c.name] or 0
	local dG, dR, dC = dO.gripScale, dO.rollingDragScale, dO.corneringStiffnessScale
	if p.tireModel == "MF61" then
		local rP, tC = p.tireRelaxation, p.tireCatalog
		local cG = Cat.getSurfaceGripMultiplier(tC, toSurf(mat))
		local thG = 1 + p.thermalGripAuthority * (tO.totalGripMultiplier - 1)
		local mu = math.max(0.05, cG * thG * dG)
		ng.relaxState.omega = c.wheelOmegaRadSec
		rxI.vx, rxI.vy, rxI.fz, rxI.muScale = vL, vR, fz, mu
		rxI.crrScale, rxI.driveTorque, rxI.brakeTorque = dR, drv, ctx.brk
		rxI.substeps = if dt > 0.01 then 8 else 4
		Rlx.stepWheelInto(rP, ng.relaxState, rxI, dt, rxO)
		local alpha, fx, fy = math.atan(-rxO.effectiveSlipY), 0, 0
		if g then
			local mir, absV = if c.isLeft then 1 else -1, math.abs(vL)
			mfI.fz, mfI.kappa, mfI.alpha = fz, rxO.effectiveSlipX, alpha * mir
			mfI.gamma, mfI.vx, mfI.pressurePa = kO.camberRad, absV, tO.hotPressurePa
			MF61.solveInto(p.mf61, mfI, mfO)
			local hi, rl = Rlx.smoothstep(1, 3, absV), tC.rollingResistance * dR * fz
			fx = rxO.fx + (mfO.fx * mu - rxO.fx - rl * math.sign(vL)) * hi
			fy = rxO.fy + (mfO.fy * mir * mu * dC - rxO.fy) * hi
			local lim, mag =
				math.max(mfO.mux, mfO.muy, rP.muPeak) * mu * fz, math.sqrt(fx * fx + fy * fy)
			local k = if mag > lim and mag > 1e-6 then lim / mag else 1
			fx, fy = fx * k, fy * k
		end
		return fx, fy, rxO.omega, math.clamp(rxO.effectiveSlipX, -3, 3), alpha, rxO.maxSaturation
	end
	SMap.resolveInto(mat, c.hitWetness, t.Simcade.tireCompound, sO)
	local th = tO.thermalGripMultiplier * tO.wearGripMultiplier * (1 - 0.9 * tO.aquaplaningRatio)
	pI.grounded, pI.normalForceN, pI.vLongMs, pI.vLatMs = g, fz, vL, vR
	pI.cornerMassKg, pI.wheelRadiusMeters = c.calibration.cornerMassKg, c.wheelRadiusMeters
	pI.wheelOmegaRadSec, pI.camberRad = c.wheelOmegaRadSec, c.camberRad
	pI.surfaceGripScale = sO.gripScale * (1 + p.thermalGripAuthority * (th - 1)) * dG
	pI.surfaceStiffnessScale, pI.surfaceRollingScale = sO.stiffnessScale * dC, sO.rollingScale * dR
	pI.driveTorqueNm, pI.brakeTorqueNm = drv, ctx.brk
	pI.externalAccelLongMs2, pI.externalAccelLatMs2 = ctx.eL, ctx.eR
	Pac.solveCornerInto(t.Simcade.pacejkaTire, pI, dt, oP)
	local w = oP.wheelOmegaNextRadSec
	return oP.fxN, oP.fyN, w, oP.slipRatio, oP.slipAngleRad, oP.gripUtilization
end
function M.reset(ngS: St)
	local p = ngS.preset
	local amb, pC = p.ambientTempC, p.tireThermal.coldPressurePa
	dI.normalLoadN, dI.lateralForceN, dI.longitudinalForceN, dI.flatRatio = 0, 0, 0, 0
	dI.inflationPressurePa, fI.grounded, fI.normalLoadN = pC, false, 0
	for _, ng in ngS.corners do
		ng.flatRatio, ng.fxN, ng.fyN = 0, 0, 0
		Brk.resetRotorState(ng.rotorState, amb)
		Thm.resetState(ng.thermalState, amb, 0)
		Env.resetState(ng.envelopingState)
		Rlx.resetState(ng.relaxState, 0)
		local rO, tO = ng.rotorOut, ng.thermalOut
		rO.temperatureC, rO.fadeScale, rO.glowIntensity = amb, 1, 0
		tO.treadTempC, tO.carcassTempC, tO.gasTempC, tO.wear = amb, amb, amb, 0
		tO.hotPressurePa, tO.totalGripMultiplier, tO.aquaplaningRatio = pC, 1, 0
		tO.thermalGripMultiplier, tO.wearGripMultiplier, tO.wetGripMultiplier = 1, 1, 1
		Def.solveInto(p.tireDeformation, dI, ng.deformOut)
		Fb.solveInto(p.tireFeedback, fI, ng.feedbackOut)
	end
end
function M.create(sus: Sus, tuneId: string?): St
	local p = NextGenPresets.get(tuneId or "Default")
	local amb, ngS: St = p.ambientTempC, ({} :: any) :: St
	ngS.preset, ngS.corners, ngS.aeroOut = p, table.create(#sus.corners), Aero.createOutput()
	ngS.cornersByName, ngS.deformByName, ngS.feedbackByName = {}, {}, {}
	for i, c in sus.corners do
		local ng: CS = ({} :: any) :: CS
		ng.rotorState, ng.rotorOut = Brk.createRotorState(amb), Brk.createRotorOutput()
		ng.thermalState, ng.thermalOut = Thm.createState(amb, 0), Thm.newOutput()
		ng.deformOut, ng.feedbackOut = Def.newOutput(), Fb.newOutput()
		ng.envelopingState, ng.relaxState = Env.createState(), Rlx.createState(0)
		ngS.corners[i], ngS.cornersByName[c.name] = ng, ng
		ngS.deformByName[c.name], ngS.feedbackByName[c.name] = ng.deformOut, ng.feedbackOut
	end
	M.reset(ngS)
	return ngS
end
function M.setCornerFlatRatio(ngS: St, name: string, flat: number)
	local ng = ngS.cornersByName[name]
	if ng then
		ng.flatRatio = math.clamp(if flat - flat == 0 then flat else 0, 0, 1)
	end
end
function M.computeAeroForceWorld(ngS: St, sus: Sus, mods: Types.PhysicsModifiers?): Vector3
	local wb, aP = sus.weightBrick, ngS.preset.aero
	local cf, v = wb.CFrame, wb.AssemblyLinearVelocity * kM
	local lk, rt, up, refH = cf.LookVector, cf.RightVector, cf.UpVector, aP.refRideHeightM
	local fH, fN, rH, rN = 0, 0, 0, 0
	for _, c in sus.corners do
		local gH = math.max(0, refH + c.currTravelMeters - c.designTravelMeters)
		local h = if c.output.grounded then gH else refH + 0.5
		fH, fN = if c.isFront then fH + h else fH, if c.isFront then fN + 1 else fN
		rH, rN = if not c.isFront then rH + h else rH, if not c.isFront then rN + 1 else rN
	end
	aI.vForwardMs, aI.vRightMs = v:Dot(lk), v:Dot(rt)
	aI.frontRideHeightM = if fN > 0 then fH / fN else refH
	aI.rearRideHeightM = if rN > 0 then rH / rN else refH
	Aero.solveInto(aP, aI, ngS.aeroOut)
	local o, ex = ngS.aeroOut, if mods then mods.extraForceWorld else nil
	local exV = if ex then Vector3.new(ex.x, ex.y, ex.z) else Vector3.zero
	return (lk * o.fxN + rt * o.fyN + up * (o.frontLiftN + o.rearLiftN) + exV) * kF
end
function M.stepCorners(ngS: St, st: Drv, t: Tun, sus: Sus, pt: Pt, dt: number, bO: number?)
	if not (dt > 0 and dt - dt == 0) then
		return
	end
	local wb, p = sus.weightBrick, ngS.preset
	local cf, speedMs = wb.CFrame, wb.AssemblyLinearVelocity.Magnitude * kM
	local up, look, right = cf.UpVector, cf.LookVector, cf.RightVector
	local fW, fS, fN, rW, rS, rN, fFd, rFd = 0, 0, 0, 0, 0, 0, 0, 0
	for i, c in sus.corners do
		local w, s, fd = c.wheelOmegaRadSec, c.slipRatio, ngS.corners[i].rotorOut.fadeScale
		drvA[c.name], bmpA[c.name] = 0, c.designTravelMeters - c.currTravelMeters
		if c.isFront then
			fW, fS, fFd, fN = fW + w, fS + s, fFd + fd, fN + 1
		else
			rW, rS, rFd, rN = rW + w, rS + s, rFd + fd, rN + 1
		end
	end
	local fD, rD, bA = math.max(fN, 1), math.max(rN, 1), p.brakeFadeAuthority
	cDI.inputTorqueNm, cDI.frontAvgOmegaRadSec = pt.wheelDriveTorqueNm, fW / fD
	cDI.rearAvgOmegaRadSec, cDI.frontSlipRatio, cDI.rearSlipRatio = rW / rD, fS / fD, rS / rD
	Diff.solveCenterInto(Diff.CENTER_PRESETS[t.Config] or p.centerDiff, cDI, dt, cDO)
	splitAxle(ngS, sus, true, cDO.frontTorqueNm, dt)
	splitAxle(ngS, sus, false, cDO.rearTorqueNm, dt)
	abI.brakePedal, abI.handbrakeInput = st.brakeOut, if st.pBrake then 1 else 0
	abI.brakingDecelMs2 = math.max(-st.acceleration:Dot(look) * kM, 0)
	abI.frontFadeScale = 1 + bA * ((if fN > 0 then fFd / fN else 1) - 1)
	abI.rearFadeScale = 1 + bA * ((if rN > 0 then rFd / rN else 1) - 1)
	Brk.solveAxleBrakesInto(p.ebd, abI, abO)
	local baseB = math.clamp(t.BasicPowertrain.brakeBias + (bO or 0), 0.1, 0.9)
	local bBias = math.clamp(baseB + p.ebdBlend * (abO.frontBias - baseB), 0.1, 0.9)
	local pBias, absA = math.clamp(t.BasicPowertrain.pBrakeBias, 0, 1), 1 - math.exp(-10 * dt)
	local amb, fDyn, rAbs = p.ambientTempC, cDO.dynamicFrontBias, abO.rearAbsAllowed
	local hbSh, aO, sT = p.ebd.handbrakeThermalFadeShare, st.assistsOut, pt.serviceBrakeTorqueNm
	local spS, drS, drC, mSp, gM = 0, 0, 0, 0, sus.gravityMs2
	rI.vehicleSpeedMs, rI.ambientTempC, tI.ambientTempC, tI.roadTempC = speedMs, amb, amb, amb + 2
	tI.coldPressurePa, fI.tireWidthM = p.tireThermal.coldPressurePa, p.tireCatalog.sectionWidthM
	for i, c in sus.corners do
		local ng, o, isF = ngS.corners[i], c.output, c.isFront
		local rO, tO, dO, fO = ng.rotorOut, ng.thermalOut, ng.deformOut, ng.feedbackOut
		local axCnt, sB = if isF then fD else rD, if isF then bBias else 1 - bBias
		local engSh = if c.driven then (if isF then fDyn else 1 - fDyn) / axCnt else 0
		local tAbs = if isF or rAbs then aO.cornerBrakeScale[i] or 1 else 1
		c.absBrakeScale = math.min(tAbs, c.absBrakeScale + (tAbs - c.absBrakeScale) * absA)
		local svc = ((sT * sB) / axCnt + (aO.cornerEscBrakeNm[i] or 0)) * c.absBrakeScale
		local pb = (pt.pBrakeTorqueNm * (if isF then pBias else 1 - pBias)) / axCnt
		rI.commandedTorqueNm, rI.wheelOmegaRadSec = svc + pb, c.wheelOmegaRadSec
		Brk.stepRotorInto(ng.rotorState, if isF then p.frontRotor else p.rearRotor, rI, dt, rO)
		local fM = 1 + bA * (rO.fadeScale - 1)
		local cBrk = svc * fM + pb * (1 - hbSh * (1 - fM)) + pt.engineBrakeTorqueNm * engSh
		local oppF = if c.isLeft then sus.frontRight else sus.frontLeft
		local oppC = if isF then oppF elseif c.isLeft then sus.rearRight else sus.rearLeft
		kI.travelMeters = bmpA[c.name]
		kI.oppositeTravelMeters = if oppC then bmpA[oppC.name] else kI.travelMeters
		kI.isLeft, kI.lateralForceN, kI.longitudinalForceN = c.isLeft, ng.fyN, ng.fxN
		Kin.solveCornerInto(if isF then p.frontKinematics else p.rearKinematics, kI, kO)
		c.camberRad = if p.useKinematicsCamber then kO.chassisCamberRad else c.camberRad
		local nF, sW, sF = o.normalForceN, o.supportWeight, o.springForceN
		local fz = if o.grounded then Contact.tireLoadN(nF, sW, sF) else 0
		local g, tS, mP = fz > 0, Units.metersToStuds(c.currTravelMeters), c.mountLocalPos
		local wFwd, wRight, nrm, vL, vR = Vector3.zAxis, Vector3.xAxis, up, 0, 0
		if g then
			nrm = if c.contactNormal:Dot(up) >= 0.80 then c.contactNormal else up
			local sA = c.steerAngleRad + (if p.useKinematicsToe then kO.chassisToeRad else 0)
			local bF = if sA ~= 0 then look * math.cos(sA) + right * math.sin(sA) else look
			local pF = bF - nrm * bF:Dot(nrm)
			local pR = if pF.Magnitude >= 1e-4 then pF.Unit:Cross(nrm) else Vector3.zero
			g = pR.Magnitude >= 1e-4
			if g then
				wFwd, wRight = pF.Unit, pR.Unit
				local vC = wb:GetVelocityAtPosition(cf:PointToWorldSpace(mP) - up * tS)
				vL, vR = vC:Dot(wFwd) * kM, vC:Dot(wRight) * kM
			end
		end
		fz = if g then fz else 0
		local sp, zC = math.max(dO.contactHalfLengthMeters, 0.04), -c.currTravelMeters
		local dz = if g then math.clamp(wFwd.Y / math.max(math.abs(nrm.Y), 0.2), -1, 1) * sp else 0
		eI.centerHeightM, eI.leadingHeightM, eI.trailingHeightM = zC, zC + dz, zC - dz
		eI.normalLoadN, eI.sampleHalfSpanM, eI.longitudinalSpeedMs = fz, sp, vL
		Env.stepInto(p.tireEnveloping, ng.envelopingState, eI, dt, eO)
		ctx.g, ctx.fz, ctx.vL, ctx.vR, ctx.brk = g, fz, vL, vR, cBrk
		ctx.eL = if g then -gM * eO.slopeEff / math.sqrt(1 + eO.slopeEff * eO.slopeEff) else 0
		ctx.eR = if g then -gM * wRight.Y else 0
		local fxN, fyN, wN, sRat, sAng, satU = solveTire(ng, c, p, t, dt)
		local effR = dO.effectiveRadiusMeters
		local sVx = vL - wN * (if effR > 0.05 then effR else c.wheelRadiusMeters)
		tI.fxN, tI.fyN, tI.slipVelXMs, tI.slipVelYMs = fxN, fyN, sVx, vR
		tI.normalLoadN, tI.waterDepthM = fz, c.hitWetness * 0.005
		tI.speedMs = math.sqrt(vL * vL + vR * vR)
		tI.rimTempC = math.min(amb + 0.15 * math.max(rO.temperatureC - amb, 0), 180)
		Thm.stepInto(p.tireThermal, ng.thermalState, tI, dt, tO)
		dI.normalLoadN, dI.lateralForceN, dI.longitudinalForceN = fz, fyN, fxN
		dI.inflationPressurePa, dI.flatRatio = tO.hotPressurePa, ng.flatRatio
		Def.solveInto(p.tireDeformation, dI, dO)
		local prevSmoke, mat = fO.smokeRate, c.hitMaterial.Name
		fI.grounded, fI.normalLoadN, fI.fxN, fI.fyN = g, fz, fxN, fyN
		fI.vxMs, fI.vyMs, fI.slipVxMs, fI.slipVyMs = vL, vR, sVx, vR
		fI.saturationU, fI.treadTempC, fI.flatRatio = satU, tO.treadTempC, ng.flatRatio
		fI.rimBottomedOut, fI.wetness, fI.surfaceName = dO.rimBottomedOut, c.hitWetness, mat
		Fb.solveInto(p.tireFeedback, fI, fO)
		fO.smokeRate = Fb.stepSmokeLag(prevSmoke, fO.smokeRate, dt)
		c.wheelOmegaRadSec, c.slipRatio, c.slipAngleRad, ng.fxN, ng.fyN = wN, sRat, sAng, fxN, fyN
		local aW = math.abs(wN)
		spS += aW * c.wheelRadiusMeters
		drS, drC = if c.driven then drS + aW else drS, if c.driven then drC + 1 else drC
		mSp = if c.driven and aW > mSp then aW else mSp
		c.tireAttachment.Position = if g then mP - Vector3.yAxis * tS else c.tireAttachment.Position
		c.tireForce.Force = if g then (wFwd * fxN + wRight * fyN) * kF else Vector3.zero
	end
	st.driveWheelSpeed, st.maxWheelSpin = if drC > 0 then drS / drC else 0, mSp
	st.avgWheelSpeed = spS / math.max(#sus.corners, 1)
end
return table.freeze(M)
