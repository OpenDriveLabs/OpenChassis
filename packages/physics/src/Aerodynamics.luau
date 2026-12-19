--!strict
--!native
--!optimize 2

-- Pure SI vehicle aerodynamics solver.
-- Chassis frame: +forward (LookVector), +right (RightVector), +up (UpVector).
-- Lift sign: negative ClA = downforce (pushes tires onto road); positive = lift.
-- References: docs/research/05-aerodynamics/01..05 (Hucho, Katz, NREL).

export type AeroTune = {
	cdA: number,
	clAFront: number,
	clARear: number,
	sideForceArea: number,
	yawMomentArmM: number,
	refRideHeightM: number,
	stallRideHeightRatio: number,
	groundEffectShare: number,
	maxGroundEffectGain: number,
}

export type AeroInput = {
	vForwardMs: number,
	vRightMs: number,
	windForwardMs: number,
	windRightMs: number,
	frontRideHeightM: number,
	rearRideHeightM: number,
	slipstreamDragReduction: number,
	dirtyAirDownforceReduction: number?,
	airDensityKgM3: number?,
}

export type AeroOutput = {
	vRelSpeedMs: number,
	yawAngleRad: number,
	dynamicPressurePa: number,
	fxN: number,
	fyN: number,
	frontLiftN: number,
	rearLiftN: number,
	totalDownforceN: number,
	frontGroundEffectGain: number,
	rearGroundEffectGain: number,
	yawMomentNm: number,
	aeroBalanceFront: number,
}

local AIR_DENSITY_ISA = 1.225 -- kg/m^3 at sea level, 15 C (ISA)
local GRAVITY_ISA = 9.80665
local MAX_DRAFT_REDUCTION = 0.65
local MAX_DIRTY_AIR_LOSS = 0.65
local EPSILON = 1e-9

local PRESETS: { [string]: AeroTune } = table.freeze({
	-- Reference sedan: Cd = 0.30, A = 2.2 m^2 -> CdA = 0.66 m^2; mild positive lift.
	Sedan = table.freeze({
		cdA = 0.66,
		clAFront = 0.11,
		clARear = 0.22,
		sideForceArea = 5.5,
		yawMomentArmM = 0.35,
		refRideHeightM = 0.15,
		stallRideHeightRatio = 0.40,
		groundEffectShare = 0.0,
		maxGroundEffectGain = 1.6,
	}),
	-- Modern sports / supercar: Cd = 0.33, A = 1.9 m^2 -> CdA = 0.627 m^2; moderate downforce.
	Sports = table.freeze({
		cdA = 0.627,
		clAFront = -0.285,
		clARear = -0.475,
		sideForceArea = 4.75,
		yawMomentArmM = 0.18,
		refRideHeightM = 0.11,
		stallRideHeightRatio = 0.40,
		groundEffectShare = 0.45,
		maxGroundEffectGain = 1.8,
	}),
	-- Winged GT / track car: Cd = 0.50, A = 1.8 m^2 -> CdA = 0.90 m^2; rear-biased downforce.
	GTTrack = table.freeze({
		cdA = 0.90,
		clAFront = -1.44,
		clARear = -2.16,
		sideForceArea = 5.4,
		yawMomentArmM = 0.08,
		refRideHeightM = 0.075,
		stallRideHeightRatio = 0.45,
		groundEffectShare = 0.60,
		maxGroundEffectGain = 2.0,
	}),
})

local Aerodynamics = {}
Aerodynamics.AIR_DENSITY_ISA = AIR_DENSITY_ISA
Aerodynamics.PRESETS = PRESETS

local function finiteOr(value: number, fallback: number): number
	if value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return value
end

function Aerodynamics.createOutput(): AeroOutput
	return {
		vRelSpeedMs = 0,
		yawAngleRad = 0,
		dynamicPressurePa = 0,
		fxN = 0,
		fyN = 0,
		frontLiftN = 0,
		rearLiftN = 0,
		totalDownforceN = 0,
		frontGroundEffectGain = 1,
		rearGroundEffectGain = 1,
		yawMomentNm = 0,
		aeroBalanceFront = 0.5,
	}
end

-- Underbody gain g(h / h_ref): x^-0.5 above stall, linear drop to 0.5 * g(x_stall) below.
function Aerodynamics.computeGroundEffectGain(
	rideHeightM: number,
	refRideHeightM: number,
	stallRatio: number,
	maxGain: number
): number
	local safeRef = math.max(finiteOr(refRideHeightM, 0.12), 0.01)
	local safeH = math.max(finiteOr(rideHeightM, safeRef), 0)
	local xStall = math.clamp(finiteOr(stallRatio, 0.4), 0.15, 0.95)
	local gainCap = math.max(finiteOr(maxGain, 2.0), 1.0)
	local x = safeH / safeRef
	local stallGain = math.min(1 / math.sqrt(xStall), gainCap)
	if x > xStall then
		return math.min(1 / math.sqrt(x), gainCap)
	end
	return stallGain * (0.5 + 0.5 * (x / xStall))
end

-- Trailing wake: f_d = exp(-d / d0), f_y = exp(-(y / w)^2). Returns (dragReduction, dirtyAirLoss).
function Aerodynamics.computeSlipstream(
	distanceBehindM: number,
	lateralOffsetM: number,
	leadWidthM: number,
	decayLengthM: number,
	maxDragReduction: number
): (number, number)
	local d = finiteOr(distanceBehindM, -1)
	if d <= 0 then
		return 0, 0
	end
	local y = finiteOr(lateralOffsetM, 0)
	local w = math.max(finiteOr(leadWidthM, 1.85), 0.25)
	local d0 = math.max(finiteOr(decayLengthM, 18.0), 0.5)
	local kMax = math.clamp(finiteOr(maxDragReduction, 0.35), 0, MAX_DRAFT_REDUCTION)
	local ratioY = y / w
	local wake = math.exp(-math.min(d / d0 + ratioY * ratioY, 50))
	return kMax * wake, math.min(0.5 * wake, MAX_DIRTY_AIR_LOSS)
end

-- Solves P_wheel = 0.5 * rho * CdA * V^3 + Crr * m * g * V via Newton's method.
function Aerodynamics.computeTopSpeedMs(
	wheelPowerW: number,
	cdA: number,
	massKg: number,
	rollingResistanceCoeff: number,
	airDensityKgM3: number?,
	gravityMs2: number?
): number
	local power = finiteOr(wheelPowerW, 0)
	local dragArea = math.max(finiteOr(cdA, 0), 0)
	if power <= 0 or dragArea <= EPSILON then
		return 0
	end
	local rho = math.max(finiteOr(airDensityKgM3 or AIR_DENSITY_ISA, AIR_DENSITY_ISA), 0.01)
	local g = math.max(finiteOr(gravityMs2 or GRAVITY_ISA, GRAVITY_ISA), 0.1)
	local aCoeff = 0.5 * rho * dragArea
	local bCoeff = math.max(finiteOr(rollingResistanceCoeff, 0), 0)
		* math.max(finiteOr(massKg, 0), 0)
		* g
	local v = (power / aCoeff) ^ (1 / 3)
	for _ = 1, 16 do
		local v2 = v * v
		local df = 3 * aCoeff * v2 + bCoeff
		if df <= EPSILON then
			break
		end
		local step = (aCoeff * v2 * v + bCoeff * v - power) / df
		v = math.max(0, v - step)
		if math.abs(step) <= 1e-6 then
			break
		end
	end
	return v
end

local function effectiveLiftArea(
	clA: number,
	geShare: number,
	geGain: number,
	dirtyAirLoss: number
): number
	if clA >= 0 then
		return clA
	end
	return clA * ((1 - geShare) + geShare * geGain) * (1 - dirtyAirLoss)
end

-- Zero-allocation hot-path solver. Writes SI forces and yaw moment into `out`.
function Aerodynamics.solveInto(tune: AeroTune, input: AeroInput, out: AeroOutput)
	local vRelFwd = finiteOr(input.vForwardMs, 0) - finiteOr(input.windForwardMs, 0)
	local vRelRight = finiteOr(input.vRightMs, 0) - finiteOr(input.windRightMs, 0)
	local rho = math.max(finiteOr(input.airDensityKgM3 or AIR_DENSITY_ISA, AIR_DENSITY_ISA), 0)

	local vRelSq = vRelFwd * vRelFwd + vRelRight * vRelRight
	local vRelSpeed = math.sqrt(vRelSq)
	local q = 0.5 * rho * vRelSq

	local cdA = math.max(finiteOr(tune.cdA, 0), 0)
	local draftRed = math.clamp(finiteOr(input.slipstreamDragReduction, 0), 0, MAX_DRAFT_REDUCTION)
	local dirtyAir =
		math.clamp(finiteOr(input.dirtyAirDownforceReduction or 0, 0), 0, MAX_DIRTY_AIR_LOSS)

	local fxN = -0.5 * rho * (cdA * (1 - draftRed)) * vRelSpeed * vRelFwd
	local fyN = -0.5 * rho * math.max(finiteOr(tune.sideForceArea, 0), 0) * vRelSpeed * vRelRight

	local geShare = math.clamp(finiteOr(tune.groundEffectShare, 0), 0, 1)
	local frontGain = Aerodynamics.computeGroundEffectGain(
		input.frontRideHeightM,
		tune.refRideHeightM,
		tune.stallRideHeightRatio,
		tune.maxGroundEffectGain
	)
	local rearGain = Aerodynamics.computeGroundEffectGain(
		input.rearRideHeightM,
		tune.refRideHeightM,
		tune.stallRideHeightRatio,
		tune.maxGroundEffectGain
	)

	local vFwdPos = math.max(vRelFwd, 0)
	local qFwd = 0.5 * rho * vFwdPos * vFwdPos
	local frontLiftN = qFwd
		* effectiveLiftArea(finiteOr(tune.clAFront, 0), geShare, frontGain, dirtyAir)
	local rearLiftN = qFwd
		* effectiveLiftArea(finiteOr(tune.clARear, 0), geShare, rearGain, dirtyAir)
	local totalLiftN = frontLiftN + rearLiftN

	out.vRelSpeedMs = vRelSpeed
	out.yawAngleRad = if vRelSpeed > EPSILON then math.atan2(vRelRight, math.abs(vRelFwd)) else 0
	out.dynamicPressurePa = q
	out.fxN = fxN
	out.fyN = fyN
	out.frontLiftN = frontLiftN
	out.rearLiftN = rearLiftN
	out.totalDownforceN = -totalLiftN
	out.frontGroundEffectGain = frontGain
	out.rearGroundEffectGain = rearGain
	out.yawMomentNm = fyN * finiteOr(tune.yawMomentArmM, 0)
	out.aeroBalanceFront = if math.abs(totalLiftN) > EPSILON then frontLiftN / totalLiftN else 0.5
end

return table.freeze(Aerodynamics)
