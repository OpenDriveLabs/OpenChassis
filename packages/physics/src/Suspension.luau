--!strict
--!native
--!optimize 2

local Units = require("./Units")
local WheelContact = require("./WheelContact")

export type SuspensionCornerTune = {
	naturalFrequencyHz: number,
	dampingRatioBump: number,
	dampingRatioRebound: number,
	restLengthMeters: number,
	bumpStopRatio: number,
	bumpStopStiffnessRatio: number,
	stiffnessNmOverride: number?,
	dampingBumpNsmOverride: number?,
	dampingReboundNsmOverride: number?,
}

export type CornerCalibration = {
	cornerMassKg: number,
	stiffnessNm: number,
	dampingBumpNsm: number,
	dampingReboundNsm: number,
	staticSagMeters: number,
	gravityMs2: number,
}

export type CornerInput = {
	grounded: boolean,
	hitDistanceMeters: number,
	compressionVelocityMs: number,
	surfaceNormalDotUp: number,
}

export type CornerOutput = {
	grounded: boolean,
	bottomedOut: boolean,
	compressionMeters: number,
	compressionRatio: number,
	wheelTravelMeters: number,
	springForceN: number,
	damperForceN: number,
	bumpStopForceN: number,
	normalForceN: number,
	normalImpulseNs: number,
	-- w = w_c(normal·up) · w_e(travel) of the candidate that set the load (0 when unsupported).
	supportWeight: number,
}

local TWO_PI = Units.TWO_PI
local MAX_CORNER_LOAD_G = 8.0

local Suspension = {}

function Suspension.computeCornerMasses(
	totalMassKg: number,
	frontWeightRatio: number,
	frontCount: number,
	rearCount: number
): (number, number)
	local safeTotalMass = math.max(totalMassKg, 1)
	local ratio = math.clamp(frontWeightRatio, 0.05, 0.95)
	local safeFrontCount = math.max(frontCount, 1)
	local safeRearCount = math.max(rearCount, 1)

	local frontMass = (safeTotalMass * ratio) / safeFrontCount
	local rearMass = (safeTotalMass * (1 - ratio)) / safeRearCount
	return frontMass, rearMass
end

function Suspension.calibrateCorner(
	cornerMassKg: number,
	tune: SuspensionCornerTune,
	gravityMs2: number?
): CornerCalibration
	local safeMass = math.max(cornerMassKg, 1)
	local safeGravity = if gravityMs2 ~= nil and gravityMs2 > 0
		then gravityMs2
		else Units.GRAVITY_EARTH_MS2
	local freqHz = math.max(tune.naturalFrequencyHz, 0.1)
	local omegaN = TWO_PI * freqHz

	local stiffnessNm = if tune.stiffnessNmOverride ~= nil and tune.stiffnessNmOverride > 0
		then tune.stiffnessNmOverride
		else safeMass * omegaN * omegaN

	local dampingBumpNsm = if tune.dampingBumpNsmOverride ~= nil
			and tune.dampingBumpNsmOverride >= 0
		then tune.dampingBumpNsmOverride
		else 2 * math.max(tune.dampingRatioBump, 0) * safeMass * omegaN

	local dampingReboundNsm = if tune.dampingReboundNsmOverride ~= nil
			and tune.dampingReboundNsmOverride >= 0
		then tune.dampingReboundNsmOverride
		else 2 * math.max(tune.dampingRatioRebound, 0) * safeMass * omegaN

	local staticSagMeters = (safeMass * safeGravity) / math.max(stiffnessNm, 1e-6)

	return {
		cornerMassKg = safeMass,
		stiffnessNm = stiffnessNm,
		dampingBumpNsm = dampingBumpNsm,
		dampingReboundNsm = dampingReboundNsm,
		staticSagMeters = staticSagMeters,
		gravityMs2 = safeGravity,
	}
end

function Suspension.solveCornerInto(
	cal: CornerCalibration,
	tune: SuspensionCornerTune,
	input: CornerInput,
	dt: number,
	out: CornerOutput
)
	local restLen = math.max(tune.restLengthMeters, 0.01)
	-- The support weight replaces the old `normal·up` load scale (spec §3.3); the shared boundary
	-- c <= C_MIN gives w = 0, so the guard and the classification agree.
	local supportWeight = if input.grounded
		then WheelContact.candidateWeight(input.surfaceNormalDotUp, input.hitDistanceMeters)
		else 0
	if not input.grounded or supportWeight <= 0 or dt <= 0 or cal.cornerMassKg <= 0 then
		out.grounded = false
		out.bottomedOut = false
		out.compressionMeters = 0
		out.compressionRatio = 0
		out.wheelTravelMeters = restLen
		out.springForceN = 0
		out.damperForceN = 0
		out.bumpStopForceN = 0
		out.normalForceN = 0
		out.normalImpulseNs = 0
		out.supportWeight = 0
		return
	end

	local wheelTravel = math.clamp(input.hitDistanceMeters, 0, restLen)
	local compression = math.clamp(restLen - input.hitDistanceMeters, 0, restLen)
	local compressionRatio = compression / restLen

	-- Stability cap prevents numerical spring explosion on extreme stiffness or large dt.
	local maxStableK = cal.cornerMassKg / (dt * dt)
	local kEff = math.min(cal.stiffnessNm, maxStableK)
	local springForceN = kEff * compression

	local bumpStopRatio = math.clamp(tune.bumpStopRatio, 0.1, 0.99)
	local bumpZone = math.max(restLen * (1 - bumpStopRatio), 0.01)
	local excess = math.max(0, compression - restLen * bumpStopRatio)
	local bumpStopStiff = math.max(tune.bumpStopStiffnessRatio, 0)
	local bumpStopForceN = kEff * bumpStopStiff * (excess * excess) / bumpZone

	-- Analytically energy-capped exponential damper scaled by min 60 Hz horizon for FPS-invariant VectorForce.
	local compVel = input.compressionVelocityMs
	local dtCap = math.max(dt, 1 / 60)
	local bottomedOut = input.hitDistanceMeters <= 0.005
	local dampingNsm = if compVel >= 0 then cal.dampingBumpNsm else cal.dampingReboundNsm
	local rate = dampingNsm / cal.cornerMassKg
	if bottomedOut and compVel > 0 then
		rate = math.max(rate, 15)
	end
	local exponent = math.clamp(rate * dtCap, 0, 50)
	local expFactor = 1 - math.exp(-exponent)
	local damperForceN = (cal.cornerMassKg / dtCap) * expFactor * compVel

	local maxNormalForceN =
		math.max(MAX_CORNER_LOAD_G * cal.cornerMassKg * cal.gravityMs2, springForceN * 1.15)
	local normalForceN = math.min(
		math.max(0, springForceN + bumpStopForceN + damperForceN) * supportWeight,
		maxNormalForceN
	)

	out.grounded = true
	out.bottomedOut = bottomedOut
	out.compressionMeters = compression
	out.compressionRatio = compressionRatio
	out.wheelTravelMeters = wheelTravel
	out.springForceN = springForceN
	out.damperForceN = damperForceN
	out.bumpStopForceN = bumpStopForceN
	out.normalForceN = normalForceN
	out.normalImpulseNs = normalForceN * dt
	out.supportWeight = supportWeight
end

function Suspension.solveCorner(
	cal: CornerCalibration,
	tune: SuspensionCornerTune,
	input: CornerInput,
	dt: number
): CornerOutput
	local out: CornerOutput = {
		grounded = false,
		bottomedOut = false,
		compressionMeters = 0,
		compressionRatio = 0,
		wheelTravelMeters = 0,
		springForceN = 0,
		damperForceN = 0,
		bumpStopForceN = 0,
		normalForceN = 0,
		normalImpulseNs = 0,
		supportWeight = 0,
	}
	Suspension.solveCornerInto(cal, tune, input, dt, out)
	return out
end

function Suspension.computeArbForceN(
	leftCompressionMeters: number,
	rightCompressionMeters: number,
	arbStiffnessNm: number
): number
	if arbStiffnessNm <= 0 then
		return 0
	end
	return arbStiffnessNm * (leftCompressionMeters - rightCompressionMeters)
end

function Suspension.computeDynamicCamberRad(
	staticCamberDeg: number,
	camberGainDegPerM: number,
	compressionMeters: number,
	staticSagMeters: number,
	isLeftWheel: boolean
): number
	local camberDeg = staticCamberDeg + camberGainDegPerM * (compressionMeters - staticSagMeters)
	local camberRad = math.rad(camberDeg)
	return if isLeftWheel then -camberRad else camberRad
end

return table.freeze(Suspension)
