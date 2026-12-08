--!strict
--!native
--!optimize 2

export type BasicTireTune = {
	gripMu: number,
	corneringStiffnessNorm: number,
	rollingResistanceCoeff: number,
	lowSpeedThresholdMs: number,
	lowSpeedLatDampingRate: number,
	restLongDampingRate: number,
}

export type TireCornerInput = {
	grounded: boolean,
	normalForceN: number,
	cornerMassKg: number,
	wheelRadiusMeters: number,
	vLongMs: number,
	vLatMs: number,
	driveTorqueNm: number,
	brakeTorqueNm: number,
}

export type TireCornerOutput = {
	fxN: number,
	fyN: number,
	impulseLongNs: number,
	impulseLatNs: number,
	slipAngleRad: number,
	gripUtilization: number,
}

local MAX_EXP_ARG = 50

local Tire = {}

function Tire.solveCornerInto(
	tune: BasicTireTune,
	input: TireCornerInput,
	dt: number,
	out: TireCornerOutput
)
	if
		not input.grounded
		or input.normalForceN <= 0
		or input.cornerMassKg <= 0
		or input.wheelRadiusMeters <= 0
		or dt <= 0
	then
		out.fxN = 0
		out.fyN = 0
		out.impulseLongNs = 0
		out.impulseLatNs = 0
		out.slipAngleRad = 0
		out.gripUtilization = 0
		return
	end

	local mass = input.cornerMassKg
	local radius = input.wheelRadiusMeters
	local normalN = input.normalForceN
	local vLong = input.vLongMs
	local vLat = input.vLatMs
	local mu = math.max(tune.gripMu, 0)

	local fDrive = input.driveTorqueNm / radius
	local fRoll = -math.max(tune.rollingResistanceCoeff, 0)
		* normalN
		* math.clamp(vLong / 0.5, -1, 1)

	local vPred = vLong + ((fDrive + fRoll) / mass) * dt
	local fBrake = 0
	if input.brakeTorqueNm > 0 then
		local fBrakeMax = input.brakeTorqueNm / radius
		local fBrakeCap = (mass * math.abs(vPred)) / dt
		fBrake = -math.sign(vPred) * math.min(fBrakeMax, fBrakeCap)
	end

	local fRest = 0
	if input.driveTorqueNm == 0 and input.brakeTorqueNm <= 0 and math.abs(vLong) < 0.25 then
		local restExp = math.clamp(math.max(tune.restLongDampingRate, 0) * dt, 0, MAX_EXP_ARG)
		fRest = -(mass / dt) * (1 - math.exp(-restExp)) * vLong
	end

	local fxRaw = fDrive + fRoll + fBrake + fRest

	local vLow = math.max(tune.lowSpeedThresholdMs, 0.1)
	local alpha = math.atan2(vLat, math.max(math.abs(vLong), vLow))
	local fySlip = -mu
		* normalN
		* math.tanh((math.max(tune.corneringStiffnessNorm, 0) * alpha) / math.max(mu, 1e-4))

	local latExp = math.clamp(math.max(tune.lowSpeedLatDampingRate, 0) * dt, 0, MAX_EXP_ARG)
	local fyVisc = -(mass / dt) * (1 - math.exp(-latExp)) * vLat

	local t = math.clamp(math.abs(vLong) / vLow, 0, 1)
	local smoothWeight = t * t * (3 - 2 * t)
	local fyRaw = (1 - smoothWeight) * fyVisc + smoothWeight * fySlip

	if fyRaw * vLat < 0 then
		local maxLatCap = (mass * math.abs(vLat)) / dt
		if math.abs(fyRaw) > maxLatCap then
			fyRaw = -math.sign(vLat) * maxLatCap
		end
	end

	local maxGrip = mu * normalN
	local mag = math.sqrt(fxRaw * fxRaw + fyRaw * fyRaw)
	local fx = fxRaw
	local fy = fyRaw
	if mag > maxGrip and mag > 1e-6 then
		local scale = maxGrip / mag
		fx *= scale
		fy *= scale
	end

	out.fxN = fx
	out.fyN = fy
	out.impulseLongNs = fx * dt
	out.impulseLatNs = fy * dt
	out.slipAngleRad = alpha
	out.gripUtilization = mag / math.max(maxGrip, 1e-6)
end

function Tire.solveCorner(tune: BasicTireTune, input: TireCornerInput, dt: number): TireCornerOutput
	local out: TireCornerOutput = {
		fxN = 0,
		fyN = 0,
		impulseLongNs = 0,
		impulseLatNs = 0,
		slipAngleRad = 0,
		gripUtilization = 0,
	}
	Tire.solveCornerInto(tune, input, dt, out)
	return out
end

return table.freeze(Tire)
