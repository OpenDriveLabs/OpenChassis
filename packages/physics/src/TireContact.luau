--!strict
--!native
--!optimize 2

-- Contact force of one grounded tire as a function of wheel speed, and the backward Euler
-- wheel substep that uses that same force (docs/specs/tire-wheel-coupling.md).

export type Contact = {
	vLongMs: number,
	vLatMs: number,
	radiusMeters: number,
	slipDenomMs: number,
	optimalSlipRatio: number,
	lateralSlip: number,
	stiffnessB: number,
	shapeC: number,
	peakD: number,
	curveE: number,
	gripN: number,
	camberGrip: number,
	camberThrustN: number,
	longSlipWeight: number,
	latSlipWeight: number,
	lowSpeedLongN: number,
	lowSpeedBrakeN: number,
	lowSpeedLatN: number,
	rollN: number,
	latCapN: number,
	stopCapN: number,
	inertiaKgm2: number,
	spinDampingNms: number,
	driveTorqueNm: number,
	brakeTorqueNm: number,
}

local MAX_OMEGA = 250
local ITERATIONS = 24
local TOLERANCE = 1e-4 -- kg*m^2*rad/s of unbalanced wheel momentum

local TireContact = {}

TireContact.MAX_OMEGA = MAX_OMEGA

function TireContact.magicFormula(slip: number, b: number, c: number, d: number, e: number): number
	local bx = b * slip
	return d * math.sin(c * math.atan(bx - e * (bx - math.atan(bx))))
end

-- Returns the longitudinal and lateral force on the chassis, the longitudinal force the
-- wheel reacts to, and the combined magnitude before friction scaling.
function TireContact.force(c: Contact, omega: number): (number, number, number, number)
	local kappa = math.clamp((omega * c.radiusMeters - c.vLongMs) / c.slipDenomMs, -3, 3)
	local sx = kappa / c.optimalSlipRatio
	local sy = c.lateralSlip
	local s = math.sqrt(sx * sx + sy * sy)

	local fxSlip = 0
	local fySlip = c.camberThrustN
	if s > 1e-12 then
		local curve = TireContact.magicFormula(
			s * c.optimalSlipRatio,
			c.stiffnessB,
			c.shapeC,
			c.peakD,
			c.curveE
		)
		local combined = c.gripN * (curve / c.peakD)
		fxSlip = combined * (sx / s)
		fySlip = -combined * c.camberGrip * (sy / s) + c.camberThrustN
	end

	local longW = c.longSlipWeight
	local fx = (1 - longW) * c.lowSpeedLongN + longW * (fxSlip + c.rollN)
	local wheelFx = (1 - longW) * c.lowSpeedBrakeN + longW * fxSlip
	local fy = (1 - c.latSlipWeight) * c.lowSpeedLatN + c.latSlipWeight * fySlip
	if fy * c.vLatMs < 0 and math.abs(fy) > c.latCapN then
		fy = -math.sign(c.vLatMs) * c.latCapN
	end

	-- The tire can stop the contact but not reverse it, unless drive torque works against
	-- the motion and exceeds the brake torque.
	local mayReverse = c.driveTorqueNm * c.vLongMs < 0
		and math.abs(c.driveTorqueNm) > c.brakeTorqueNm
	if not mayReverse and fx * c.vLongMs < 0 and math.abs(fx) > c.stopCapN then
		local scale = c.stopCapN / math.abs(fx)
		fx *= scale
		wheelFx *= scale
	end

	local mag = math.sqrt(fx * fx + fy * fy)
	if mag > c.gripN and mag > 1e-6 then
		local scale = c.gripN / mag
		fx *= scale
		fy *= scale
		wheelFx *= scale
	end
	return fx, fy, wheelFx, mag
end

-- Unbalanced wheel momentum at the end of a substep that starts at `omega0`.
function TireContact.residual(
	c: Contact,
	omega0: number,
	omega: number,
	brakeNm: number,
	dt: number
): number
	local _, _, wheelFx = TireContact.force(c, omega)
	local torque = c.driveTorqueNm - brakeNm - wheelFx * c.radiusMeters - c.spinDampingNms * omega
	return c.inertiaKgm2 * (omega - omega0) - torque * dt
end

-- The brake is a Coulomb torque: it holds the wheel at zero when it can, and otherwise
-- opposes the direction of rotation at the end of the substep.
function TireContact.solveWheel(c: Contact, omega0: number, dt: number): number
	local residual = TireContact.residual
	local brakeNm = 0
	local start = math.clamp(omega0, -MAX_OMEGA, MAX_OMEGA)
	if c.brakeTorqueNm > 0 then
		local atZero = residual(c, omega0, 0, 0, dt)
		if math.abs(atZero) <= c.brakeTorqueNm * dt then
			return 0
		end
		local side = if atZero < 0 then 1 else -1
		brakeNm = side * c.brakeTorqueNm
		if start * side <= 0 then
			start = 0
		end
	end

	local startR = residual(c, omega0, start, brakeNm, dt)
	if math.abs(startR) <= TOLERANCE then
		return start
	end
	-- Signed so the residual is negative at `near` and positive at `far`.
	local direction = if startR < 0 then 1 else -1
	local near, nearR = start, startR * direction
	local bound = direction * MAX_OMEGA
	if brakeNm * direction < 0 then
		bound = 0
	end

	-- First guess: the substep linearised with the small-slip stiffness, which lands within
	-- tolerance away from the slip peak. Rolling speed narrows the bracket otherwise.
	local stiffness = c.longSlipWeight
		* c.stiffnessB
		* c.shapeC
		* c.gripN
		* c.radiusMeters
		* c.radiusMeters
		/ c.slipDenomMs
	local far, farR = bound, 0
	local found = false
	local guess = start - startR / (c.inertiaKgm2 + (stiffness + c.spinDampingNms) * dt)
	for probe = 1, 2 do
		if (guess - near) * direction > 0 and (bound - guess) * direction > 0 then
			local guessR = residual(c, omega0, guess, brakeNm, dt) * direction
			if math.abs(guessR) <= TOLERANCE then
				return guess
			end
			if guessR > 0 then
				far, farR = guess, guessR
				found = true
				break
			end
			near, nearR = guess, guessR
		end
		if probe == 1 then
			guess = c.vLongMs / c.radiusMeters
		end
	end
	if not found then
		farR = residual(c, omega0, far, brakeNm, dt) * direction
		if farR <= 0 then
			return far
		end
	end

	-- Regula falsi with the Illinois correction.
	local side = 0
	local mid = near
	for _ = 1, ITERATIONS do
		mid = near - nearR * (far - near) / (farR - nearR)
		local midR = residual(c, omega0, mid, brakeNm, dt) * direction
		if math.abs(midR) <= TOLERANCE then
			break
		end
		if midR > 0 then
			far, farR = mid, midR
			if side == 1 then
				nearR *= 0.5
			end
			side = 1
		else
			near, nearR = mid, midR
			if side == -1 then
				farR *= 0.5
			end
			side = -1
		end
	end
	return mid
end

function TireContact.newContact(): Contact
	return {
		vLongMs = 0,
		vLatMs = 0,
		radiusMeters = 1,
		slipDenomMs = 1,
		optimalSlipRatio = 1,
		lateralSlip = 0,
		stiffnessB = 0,
		shapeC = 1,
		peakD = 1,
		curveE = 0,
		gripN = 0,
		camberGrip = 1,
		camberThrustN = 0,
		longSlipWeight = 0,
		latSlipWeight = 0,
		lowSpeedLongN = 0,
		lowSpeedBrakeN = 0,
		lowSpeedLatN = 0,
		rollN = 0,
		latCapN = 0,
		stopCapN = 0,
		inertiaKgm2 = 1,
		spinDampingNms = 0,
		driveTorqueNm = 0,
		brakeTorqueNm = 0,
	}
end

-- Wheel speed after a step with the wheel off the ground.
local function computeBrakeSign(omega: number, driveTorque: number): number
	if math.abs(omega) > 0.05 then
		return math.sign(omega)
	elseif math.abs(driveTorque) > 1e-4 then
		return math.sign(driveTorque)
	end
	return 0
end

function TireContact.stepAirborneOmega(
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

return table.freeze(TireContact)
