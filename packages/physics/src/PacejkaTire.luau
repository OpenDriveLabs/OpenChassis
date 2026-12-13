--!strict
--!native
--!optimize 2

export type PacejkaTireTune = {
	pacejkaB: number,
	pacejkaC: number,
	pacejkaD: number,
	pacejkaE: number,
	baseGripScale: number,
	optimalSlipRatio: number,
	optimalSlipAngleRad: number,
	referenceLoadN: number,
	loadSensitivity: number,
	minLoadGripScale: number,
	maxLoadGripScale: number,
	camberThrustCoeff: number,
	camberGripLoss: number,
	wheelInertiaKgm2: number,
	spinDampingNms: number,
	rollingResistanceCoeff: number,
	lowSpeedThresholdMs: number,
	lowSpeedLatDampingRate: number,
	restLongDampingRate: number,
}

export type PacejkaCornerInput = {
	grounded: boolean,
	normalForceN: number,
	cornerMassKg: number,
	wheelRadiusMeters: number,
	vLongMs: number,
	vLatMs: number,
	wheelOmegaRadSec: number,
	camberRad: number,
	surfaceGripScale: number,
	surfaceStiffnessScale: number,
	surfaceRollingScale: number,
	driveTorqueNm: number,
	brakeTorqueNm: number,
	-- Acceleration the body gets from something other than this tire (gravity on a slope).
	-- Used for contact prediction and the brake stopping bound. Defaults to zero.
	externalAccelLongMs2: number?,
	externalAccelLatMs2: number?,
}

export type PacejkaCornerOutput = {
	fxN: number,
	fyN: number,
	impulseLongNs: number,
	impulseLatNs: number,
	wheelOmegaNextRadSec: number,
	slipRatio: number,
	slipAngleRad: number,
	effectiveMu: number,
	gripUtilization: number,
}

local TireContact = require("./TireContact")

local MAX_EXP_ARG = 50
local SUBSTEP_SEC = 1 / 120
-- Near breakaway the step size decides whether the wheel spins up, so it halves there.
local HARD_SUBSTEP_SEC = 1 / 240
local HARD_TORQUE_SHARE = 0.6
local MAX_SUBSTEPS = 240
local MIN_DRIVE_NM = 1e-4

-- One record reused by every call, so the hot path allocates nothing.
local contact = TireContact.newContact()

local PacejkaTire = {}

PacejkaTire.evaluateMagicFormula = TireContact.magicFormula

function PacejkaTire.solveCornerInto(
	tune: PacejkaTireTune,
	input: PacejkaCornerInput,
	dt: number,
	out: PacejkaCornerOutput
)
	local omega = input.wheelOmegaRadSec
	local radius = input.wheelRadiusMeters
	local inertia = math.max(tune.wheelInertiaKgm2, 0.05)
	local spinDamp = math.max(tune.spinDampingNms, 0)
	local drive = input.driveTorqueNm
	local brake = math.max(input.brakeTorqueNm, 0)

	if dt <= 0 or radius <= 0 then
		out.fxN = 0
		out.fyN = 0
		out.impulseLongNs = 0
		out.impulseLatNs = 0
		out.wheelOmegaNextRadSec = omega
		out.slipRatio = 0
		out.slipAngleRad = 0
		out.effectiveMu = 0
		out.gripUtilization = 0
		return
	end

	if not input.grounded or input.normalForceN <= 0 or input.cornerMassKg <= 0 then
		out.fxN = 0
		out.fyN = 0
		out.impulseLongNs = 0
		out.impulseLatNs = 0
		out.wheelOmegaNextRadSec =
			TireContact.stepAirborneOmega(omega, drive, brake, inertia, spinDamp, dt)
		out.slipRatio = 0
		out.slipAngleRad = 0
		out.effectiveMu = 0
		out.gripUtilization = 0
		return
	end

	local rawFz = input.normalForceN
	local fzRef = math.max(tune.referenceLoadN, 1)
	local fz = math.min(rawFz, 3.0 * fzRef)
	local mass = input.cornerMassKg
	if math.abs(drive) <= MIN_DRIVE_NM then
		drive = 0
	end

	local loadScale = math.clamp(
		1 - tune.loadSensitivity * ((fz - fzRef) / fzRef),
		tune.minLoadGripScale,
		tune.maxLoadGripScale
	)
	local muEff = math.max(
		0.05,
		tune.baseGripScale
			* math.max(tune.pacejkaD, 0.05)
			* math.max(input.surfaceGripScale, 0.05)
			* loadScale
	)

	local camberClamped = math.clamp(input.camberRad, -0.26, 0.26)
	local vLow = math.max(tune.lowSpeedThresholdMs, 0.2)
	local aOpt = math.max(tune.optimalSlipAngleRad, 0.02)
	local maxGrip = muEff * fz

	local hard = math.max(math.abs(drive), brake) > HARD_TORQUE_SHARE * maxGrip * radius
	local substep = if hard then HARD_SUBSTEP_SEC else SUBSTEP_SEC
	local count = math.clamp(math.ceil(dt / substep - 1e-6), 1, MAX_SUBSTEPS)
	local step = dt / count
	local dtCap = math.max(step, 1 / 60)
	local latExp = math.clamp(math.max(tune.lowSpeedLatDampingRate, 0) * dtCap, 0, MAX_EXP_ARG)
	local latDamp = -(mass / dtCap) * (1 - math.exp(-latExp))
	local restExp = math.clamp(math.max(tune.restLongDampingRate, 0) * dtCap, 0, MAX_EXP_ARG)
	local restDamp = -(mass / dtCap) * (1 - math.exp(-restExp))
	local syncBlend = 1 - math.exp(-math.clamp(25 * step, 0, MAX_EXP_ARG))
	local rollingScale = math.max(tune.rollingResistanceCoeff, 0)
		* math.max(input.surfaceRollingScale, 0)
		* fz
	local accelLong = input.externalAccelLongMs2 or 0
	local accelLat = input.externalAccelLatMs2 or 0
	local brakeLimit = brake / radius

	local c = contact
	c.radiusMeters = radius
	c.optimalSlipRatio = math.max(tune.optimalSlipRatio, 0.02)
	c.stiffnessB = math.max(tune.pacejkaB, 0.1) * math.max(input.surfaceStiffnessScale, 0.1)
	-- C <= 2 and E <= 1 keep sin(C * atan(...)) >= 0: the Magic Formula term never reverses sign.
	-- Camber thrust is added on top of it and may still point along the lateral slip.
	c.shapeC = math.clamp(tune.pacejkaC, 0.1, 2)
	c.curveE = math.min(tune.pacejkaE, 1)
	c.peakD = math.max(tune.pacejkaD, 1e-4)
	c.gripN = maxGrip
	c.camberGrip = math.clamp(1 - tune.camberGripLoss * camberClamped * camberClamped, 0.75, 1.05)
	c.camberThrustN = fz * muEff * tune.camberThrustCoeff * camberClamped
	c.inertiaKgm2 = inertia
	c.spinDampingNms = spinDamp
	c.driveTorqueNm = drive
	c.brakeTorqueNm = brake

	omega = math.clamp(omega, -TireContact.MAX_OMEGA, TireContact.MAX_OMEGA)

	local vLong = input.vLongMs
	local vLat = input.vLatMs
	local impulseLong = 0
	local impulseLat = 0
	local solved = omega
	local alpha = 0
	local mag = 0
	local vDenom = vLow
	local slipVLong = vLong

	for _ = 1, count do
		local absVLong = math.abs(vLong)
		vDenom = math.max(absVLong, vLow)
		alpha = math.atan2(vLat, vDenom)
		local fRoll = -rollingScale * math.clamp(vLong / 0.5, -1, 1)

		local stopCap = (mass * absVLong) / dtCap
		local fBrakeLow = 0
		if brake > 0 and drive == 0 then
			-- Balance gravity even at rest. The stopping bound must allow that same
			-- reaction when a small downhill speed is already present.
			local stopForce = -mass * (vLong / dtCap + accelLong)
			fBrakeLow = math.clamp(stopForce - fRoll, -brakeLimit, brakeLimit)
			stopCap = math.abs(stopForce)
		end
		local fRest = 0
		if drive == 0 and brake <= 0 and absVLong < 0.25 then
			fRest = restDamp * vLong
		end

		local t = math.clamp(absVLong / vLow, 0, 1)
		local smoothW = t * t * (3 - 2 * t)
		local pacWeight = if drive ~= 0 then 1 else smoothW

		c.vLongMs = vLong
		c.vLatMs = vLat
		c.slipDenomMs = vDenom
		c.lateralSlip = alpha / aOpt
		c.longSlipWeight = pacWeight
		c.latSlipWeight = smoothW
		c.lowSpeedLongN = fRoll + fBrakeLow + fRest
		c.lowSpeedBrakeN = fBrakeLow
		c.lowSpeedLatN = latDamp * vLat
		c.rollN = fRoll
		c.latCapN = (mass * math.abs(vLat)) / dtCap
		c.stopCapN = stopCap

		local omegaStart = omega
		solved = TireContact.solveWheel(c, omegaStart, step)
		local fx, fy, _, stepMag = TireContact.force(c, solved)
		mag = stepMag
		slipVLong = vLong
		omega = solved

		-- Low-speed kinematic roll synchronisation; a wheel held by the brake stays at zero.
		if pacWeight < 1 and not (brake > 0 and solved == 0) then
			local rollOmega = if brake > 0 and absVLong < 0.15 then 0 else vLong / radius
			omega += (rollOmega - omega) * (1 - pacWeight) * syncBlend
			if absVLong < 0.05 and math.abs(omega) < 0.15 then
				omega = 0
			end
			if drive == 0 then
				-- Synchronisation may not add more energy than this substep removed.
				local vNext = vLong + fx * step / mass
				local budget = mass * (vLong * vLong - vNext * vNext)
					+ inertia * omegaStart * omegaStart
				local cap = math.max(math.sqrt(math.max(budget, 0) / inertia), math.abs(solved))
				omega = math.clamp(omega, -cap, cap)
			end
		end
		omega = math.clamp(omega, -TireContact.MAX_OMEGA, TireContact.MAX_OMEGA)

		impulseLong += fx * step
		impulseLat += fy * step
		vLong += (fx / mass + accelLong) * step
		vLat += (fy / mass + accelLat) * step
	end

	out.fxN = impulseLong / dt
	out.fyN = impulseLat / dt
	out.impulseLongNs = impulseLong
	out.impulseLatNs = impulseLat
	out.wheelOmegaNextRadSec = omega
	out.slipRatio = math.clamp((solved * radius - slipVLong) / vDenom, -3, 3)
	out.slipAngleRad = alpha
	out.effectiveMu = muEff
	out.gripUtilization = mag / math.max(maxGrip, 1e-6)
end

function PacejkaTire.solveCorner(
	tune: PacejkaTireTune,
	input: PacejkaCornerInput,
	dt: number
): PacejkaCornerOutput
	local out: PacejkaCornerOutput = {
		fxN = 0,
		fyN = 0,
		impulseLongNs = 0,
		impulseLatNs = 0,
		wheelOmegaNextRadSec = input.wheelOmegaRadSec,
		slipRatio = 0,
		slipAngleRad = 0,
		effectiveMu = 0,
		gripUtilization = 0,
	}
	PacejkaTire.solveCornerInto(tune, input, dt, out)
	return out
end

return table.freeze(PacejkaTire)
