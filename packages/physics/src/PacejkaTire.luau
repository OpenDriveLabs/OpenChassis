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

local MAX_EXP_ARG = 50

local PacejkaTire = {}

function PacejkaTire.evaluateMagicFormula(
	slip: number,
	b: number,
	c: number,
	d: number,
	e: number
): number
	local bx = b * slip
	local atanBx = math.atan(bx)
	return d * math.sin(c * math.atan(bx - e * (bx - atanBx)))
end

local function computeBrakeSign(omega: number, driveTorque: number): number
	if math.abs(omega) > 0.05 then
		return math.sign(omega)
	elseif math.abs(driveTorque) > 1e-4 then
		return math.sign(driveTorque)
	end
	return 0
end

local function stepAirborneOmega(
	omega: number,
	drive: number,
	brake: number,
	inertia: number,
	spinDamp: number,
	dt: number
): number
	local bSign = computeBrakeSign(omega, drive)
	local netT = drive - brake * bSign - spinDamp * omega
	local nextOmega = omega + (netT * dt) / math.max(inertia + spinDamp * dt, 1e-6)
	if brake > 0 and drive == 0 and omega * nextOmega < 0 then
		return 0
	end
	return math.clamp(nextOmega, -250, 250)
end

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
		out.wheelOmegaNextRadSec = stepAirborneOmega(omega, drive, brake, inertia, spinDamp, dt)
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
	local vLong = input.vLongMs
	local vLat = input.vLatMs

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
	local camberGrip =
		math.clamp(1 - tune.camberGripLoss * camberClamped * camberClamped, 0.75, 1.05)
	local camberThrustN = fz * muEff * tune.camberThrustCoeff * camberClamped

	local vLow = math.max(tune.lowSpeedThresholdMs, 0.2)
	local absVLong = math.abs(vLong)
	local vDenom = math.max(absVLong, vLow)

	local kappa = math.clamp((omega * radius - vLong) / vDenom, -3, 3)
	local alpha = math.atan2(vLat, vDenom)

	local kOpt = math.max(tune.optimalSlipRatio, 0.02)
	local aOpt = math.max(tune.optimalSlipAngleRad, 0.02)
	local sx = kappa / kOpt
	local sy = alpha / aOpt
	local s = math.sqrt(sx * sx + sy * sy)

	local bEff = math.max(tune.pacejkaB, 0.1) * math.max(input.surfaceStiffnessScale, 0.1)
	-- C <= 2 and E <= 1 keep sin(C * atan(...)) >= 0: the Magic Formula term never reverses sign.
	-- Camber thrust is added on top of it and may still point along the lateral slip.
	local cVal = math.clamp(tune.pacejkaC, 0.1, 2)
	local eVal = math.min(tune.pacejkaE, 1)
	local dNorm = math.max(tune.pacejkaD, 1e-4)

	local fxPac = 0
	local fyPac = camberThrustN
	if s > 1e-6 then
		local pVal = PacejkaTire.evaluateMagicFormula(s * kOpt, bEff, cVal, dNorm, eVal)
		local fComb = fz * muEff * (pVal / dNorm)
		fxPac = fComb * (sx / s)
		fyPac = -fComb * camberGrip * (sy / s) + camberThrustN
		local isFreeSpinPush = (math.abs(drive) <= 1e-4 and (brake <= 0 or fxPac * vLong >= 0))
			or (drive ~= 0 and fxPac * drive < 0 and brake <= 0)
		if isFreeSpinPush and math.abs(fxPac) > 1e-4 then
			local maxSpinTransferN = (inertia * math.abs(omega - vLong / radius))
				/ math.max(radius * dt, 1e-6)
			if math.abs(fxPac) > maxSpinTransferN then
				fxPac = math.sign(fxPac) * maxSpinTransferN
			end
		end
	end

	local fDrive = drive / radius
	local fRoll = -math.max(tune.rollingResistanceCoeff, 0)
		* math.max(input.surfaceRollingScale, 0)
		* fz
		* math.clamp(vLong / 0.5, -1, 1)

	local dtCap = math.max(dt, 1 / 60)
	local vPred = vLong + ((fDrive + fRoll) / mass) * dtCap
	local fBrakeLow = 0
	if brake > 0 then
		fBrakeLow = -math.sign(vPred) * math.min(brake / radius, (mass * math.abs(vPred)) / dtCap)
	end

	local fRest = 0
	if drive == 0 and brake <= 0 and absVLong < 0.25 then
		local restExp = math.clamp(math.max(tune.restLongDampingRate, 0) * dtCap, 0, MAX_EXP_ARG)
		fRest = -(mass / dtCap) * (1 - math.exp(-restExp)) * vLong
	end

	local fxLow = fDrive + fRoll + fBrakeLow + fRest
	local latExp = math.clamp(math.max(tune.lowSpeedLatDampingRate, 0) * dtCap, 0, MAX_EXP_ARG)
	local fyVisc = -(mass / dtCap) * (1 - math.exp(-latExp)) * vLat

	local t = math.clamp(absVLong / vLow, 0, 1)
	local smoothW = t * t * (3 - 2 * t)
	local fxRaw = if math.abs(drive) > 1e-4
		then fxPac + fRoll
		else (1 - smoothW) * fxLow + smoothW * (fxPac + fRoll)
	local fyRaw = (1 - smoothW) * fyVisc + smoothW * fyPac

	if fyRaw * vLat < 0 then
		local maxLatCap = (mass * math.abs(vLat)) / dtCap
		if math.abs(fyRaw) > maxLatCap then
			fyRaw = -math.sign(vLat) * maxLatCap
		end
	end

	local maxGrip = muEff * fz
	local mag = math.sqrt(fxRaw * fxRaw + fyRaw * fyRaw)
	local fx = fxRaw
	local fy = fyRaw
	if mag > maxGrip and mag > 1e-6 then
		local scale = maxGrip / mag
		fx *= scale
		fy *= scale
	end

	local pacWeight = if math.abs(drive) > 1e-4 then 1 else smoothW
	local kOmega = ((bEff * cVal * muEff * fz * radius * radius) / vDenom) * pacWeight
	local bSign = computeBrakeSign(omega, drive)
	local netTorque = drive - brake * bSign - fx * radius - spinDamp * omega
	local omegaNext = omega + (netTorque * dt) / math.max(inertia + (kOmega + spinDamp) * dt, 1e-6)
	if brake > 0 and drive == 0 and omega * omegaNext < 0 then
		omegaNext = 0
	end
	if pacWeight < 1 then
		local rollOmega = if brake > 0 and absVLong < 0.15 then 0 else vLong / radius
		local syncAlpha = (1 - pacWeight) * (1 - math.exp(-math.clamp(25 * dt, 0, MAX_EXP_ARG)))
		omegaNext = omegaNext + (rollOmega - omegaNext) * syncAlpha
		if absVLong < 0.05 and math.abs(omegaNext) < 0.15 then
			omegaNext = 0
		end
	end
	omegaNext = math.clamp(omegaNext, -250, 250)

	out.fxN = fx
	out.fyN = fy
	out.impulseLongNs = fx * dt
	out.impulseLatNs = fy * dt
	out.wheelOmegaNextRadSec = omegaNext
	out.slipRatio = math.clamp((omegaNext * radius - vLong) / vDenom, -3, 3)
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
