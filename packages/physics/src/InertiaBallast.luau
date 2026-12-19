--!strict
--!native
--!optimize 2

-- Pure SI 3D mass, CG, rotational inertia, load transfer, and Roblox ballast solver.
-- Local frame: +X right (width), +Y up (height), -Z forward (length); origin at axle midpoint.
-- References: docs/research/02-mass-weight-inertia/01..04 (Gillespie, Milliken, NHTSA SSF).

local Units = require("./Units")

export type ChassisMassSpec = {
	totalMassKg: number,
	wheelbaseM: number,
	trackWidthM: number,
	frontWeightFraction: number,
	cgHeightM: number,
	bodyWidthM: number,
	bodyHeightM: number,
	dynamicIndex: number,
	gravityMs2: number?,
}

export type MassCalibration = {
	frontAxleToCgM: number,
	cgToRearAxleM: number,
	cgLocalY_M: number,
	cgLocalZ_M: number,
	frontAxleLoadN: number,
	rearAxleLoadN: number,
	ixxKgm2: number,
	iyyKgm2: number,
	izzKgm2: number,
	dynamicIndex: number,
	staticStabilityFactor: number,
}

export type LoadTransferOutput = {
	dFzLongN: number,
	dFzLatTotalN: number,
	frontAxleLoadN: number,
	rearAxleLoadN: number,
	flLoadN: number,
	frLoadN: number,
	rlLoadN: number,
	rrLoadN: number,
}

export type BallastSolverInput = {
	targetMassKg: number,
	targetCgY_M: number,
	targetCgZ_M: number,
	targetIzzKgm2: number,
	bodyMassKg: number,
	bodyCgY_M: number,
	bodyCgZ_M: number,
	bodyIzzKgm2: number,
	maxHalfLengthM: number,
	maxWidthM: number,
	maxHeightM: number,
}

export type BallastBlock = {
	massKg: number,
	size: vector,
	offset: vector,
	densityKgM3: number,
}

export type BallastLayout = {
	front: BallastBlock,
	rear: BallastBlock,
	center: BallastBlock,
	achievedMassKg: number,
	achievedCgY_M: number,
	achievedCgZ_M: number,
	achievedIzzKgm2: number,
	saturated: boolean,
}

-- 1 RMU/stud^3 = 21.952 / 0.28^3 = 1000 kg/m^3; Roblox caps PhysicalProperties density at 100.
local ROBLOX_MAX_DENSITY_KG_M3 = 100000
local TARGET_MAX_DENSITY_KG_M3 = 80000
local EPSILON = 1e-9

local PRESETS: { [string]: ChassisMassSpec } = table.freeze({
	-- Reference sedan: m = 1500 kg, L = 2.70 m, a = 1.20 m, b = 1.50 m, h = 0.55 m, t = 1.55 m.
	Sedan = table.freeze({
		totalMassKg = 1500,
		wheelbaseM = 2.70,
		trackWidthM = 1.55,
		frontWeightFraction = 1.50 / 2.70,
		cgHeightM = 0.55,
		bodyWidthM = 1.80,
		bodyHeightM = 1.15,
		dynamicIndex = 1.0,
	}),
	Sports = table.freeze({
		totalMassKg = 1450,
		wheelbaseM = 2.65,
		trackWidthM = 1.58,
		frontWeightFraction = 0.48,
		cgHeightM = 0.45,
		bodyWidthM = 1.90,
		bodyHeightM = 0.95,
		dynamicIndex = 0.92,
	}),
	SUV = table.freeze({
		totalMassKg = 2400,
		wheelbaseM = 2.95,
		trackWidthM = 1.62,
		frontWeightFraction = 0.54,
		cgHeightM = 0.72,
		bodyWidthM = 2.00,
		bodyHeightM = 1.55,
		dynamicIndex = 1.02,
	}),
})

local InertiaBallast = {}
InertiaBallast.ROBLOX_MAX_DENSITY_KG_M3 = ROBLOX_MAX_DENSITY_KG_M3
InertiaBallast.PRESETS = PRESETS

local function finiteOr(v: number, fb: number): number
	return if v ~= v or math.abs(v) == math.huge then fb else v
end

local function readSpec(spec: ChassisMassSpec): (number, number, number, number, number, number)
	local g =
		math.max(finiteOr(spec.gravityMs2 or Units.GRAVITY_EARTH_MS2, Units.GRAVITY_EARTH_MS2), 0.1)
	return math.max(finiteOr(spec.totalMassKg, 1500), 1),
		math.max(finiteOr(spec.wheelbaseM, 2.7), 0.2),
		math.max(finiteOr(spec.trackWidthM, 1.55), 0.2),
		math.clamp(finiteOr(spec.frontWeightFraction, 0.5), 0.15, 0.85),
		math.max(finiteOr(spec.cgHeightM, 0.55), 0.05),
		g
end

-- Dynamic index DI = k_z^2 / (a * b) = Izz / (m * a * b).
function InertiaBallast.computeDynamicIndex(izz: number, mass: number, a: number, b: number): number
	local d = math.max(finiteOr(mass, 0), 0)
		* math.max(finiteOr(a, 0), 0)
		* math.max(finiteOr(b, 0), 0)
	return if d > EPSILON then math.max(finiteOr(izz, 0), 0) / d else 0
end

-- Uniform cuboid inertia in vehicle axes: (Ixx roll, Iyy pitch, Izz yaw) in kg*m^2.
function InertiaBallast.computeBoxInertia(
	m: number,
	wX: number,
	hY: number,
	lZ: number
): (number, number, number)
	local f, w, h, l =
		math.max(finiteOr(m, 0), 0) / 12,
		math.max(finiteOr(wX, 0), 0),
		math.max(finiteOr(hY, 0), 0),
		math.max(finiteOr(lZ, 0), 0)
	return f * (w * w + h * h), f * (h * h + l * l), f * (w * w + l * l)
end

-- Option C upward gravity compensation force (N) when world gravity exceeds SI gravity.
function InertiaBallast.computeGravityCompForceN(
	m: number,
	worldG: number,
	targetG: number?
): number
	local gT = math.max(finiteOr(targetG or Units.GRAVITY_EARTH_MS2, Units.GRAVITY_EARTH_MS2), 0)
	return math.max(finiteOr(m, 0), 0)
		* (math.max(finiteOr(worldG, Units.GRAVITY_EARTH_MS2), 0) - gT)
end

-- Zero-allocation CG, static axle loads, 3D inertia (Ixx/Iyy/Izz), dynamic index, and SSF.
function InertiaBallast.computeCalibrationInto(spec: ChassisMassSpec, out: MassCalibration)
	local mass, wb, track, wf, cgH, g = readSpec(spec)
	local bodyW = math.max(finiteOr(spec.bodyWidthM, track), 0.2)
	local bodyH = math.max(finiteOr(spec.bodyHeightM, cgH * 2), 0.2)
	local di = math.clamp(finiteOr(spec.dynamicIndex, 1.0), 0.4, 2.0)

	local b = wf * wb
	local a = wb - b
	local weightN = mass * g
	local izz = di * mass * a * b
	local ixx = math.max((mass / 12) * (bodyW * bodyW + bodyH * bodyH), 0.05 * izz)
	local iyy = math.max(
		izz - (mass / 12) * (bodyW * bodyW - bodyH * bodyH),
		math.max(0.5 * izz, izz - ixx + 1e-3)
	)

	out.frontAxleToCgM, out.cgToRearAxleM = a, b
	out.cgLocalY_M, out.cgLocalZ_M = cgH, 0.5 * (a - b)
	out.frontAxleLoadN, out.rearAxleLoadN = weightN * wf, weightN * (1 - wf)
	out.ixxKgm2, out.iyyKgm2, out.izzKgm2 = ixx, iyy, izz
	out.dynamicIndex = InertiaBallast.computeDynamicIndex(izz, mass, a, b)
	out.staticStabilityFactor = track / (2 * cgH)
end

-- Zero-allocation quasi-static longitudinal & lateral load transfer solver.
-- accelLongMs2: >0 acceleration, <0 braking (rear -> front). accelLatMs2: >0 right turn.
function InertiaBallast.solveLoadTransferInto(
	spec: ChassisMassSpec,
	accelLongMs2: number,
	accelLatMs2: number,
	frontRollShare: number,
	out: LoadTransferOutput
)
	local mass, wb, track, wf, cgH, g = readSpec(spec)
	local weightN = mass * g
	local dFzLong = (mass * finiteOr(accelLongMs2, 0) * cgH) / wb
	local dFzLat = (mass * finiteOr(accelLatMs2, 0) * cgH) / track
	local dFzLatF = dFzLat * math.clamp(finiteOr(frontRollShare, 0.55), 0, 1)
	local dFzLatR = dFzLat - dFzLatF
	local frontAxle = math.clamp(weightN * wf - dFzLong, 0, weightN)
	local rearAxle = math.clamp(weightN * (1 - wf) + dFzLong, 0, weightN)

	out.dFzLongN, out.dFzLatTotalN = dFzLong, dFzLat
	out.frontAxleLoadN, out.rearAxleLoadN = frontAxle, rearAxle
	out.flLoadN, out.frLoadN =
		math.max(0, frontAxle * 0.5 + dFzLatF), math.max(0, frontAxle * 0.5 - dFzLatF)
	out.rlLoadN, out.rrLoadN =
		math.max(0, rearAxle * 0.5 + dFzLatR), math.max(0, rearAxle * 0.5 - dFzLatR)
end

local function writeBlock(block: BallastBlock, m: number, size: vector, oy: number, oz: number)
	block.massKg, block.size = m, size
	block.offset = vector.create(0, oy, oz)
	block.densityKgM3 = m / math.max(size.x * size.y * size.z, EPSILON)
end

-- Zero-allocation 3-block (front, rear, center) ballast solver matching mass, CG, and Izz.
function InertiaBallast.solveBallastInto(input: BallastSolverInput, out: BallastLayout)
	local targetMass = math.max(finiteOr(input.targetMassKg, 1500), 1)
	local targetCgY, targetCgZ = finiteOr(input.targetCgY_M, 0.55), finiteOr(input.targetCgZ_M, 0)
	local targetIzz = math.max(finiteOr(input.targetIzzKgm2, 2000), 1)
	local bodyMass = math.clamp(finiteOr(input.bodyMassKg, 0), 0, targetMass * 0.95)
	local bodyCgY, bodyCgZ =
		finiteOr(input.bodyCgY_M, targetCgY), finiteOr(input.bodyCgZ_M, targetCgZ)
	local bodyIzz = math.max(finiteOr(input.bodyIzzKgm2, 0), 0)
	local maxHalfL, maxW, maxH =
		math.max(finiteOr(input.maxHalfLengthM, 1.8), 0.25),
		math.max(finiteOr(input.maxWidthM, 1.0), 0.2),
		math.max(finiteOr(input.maxHeightM, 0.30), 0.1)

	local ballastMass = targetMass - bodyMass
	local ballastCgY = (targetMass * targetCgY - bodyMass * bodyCgY) / ballastMass
	local ballastCgZ = (targetMass * targetCgZ - bodyMass * bodyCgZ) / ballastMass

	local bx, by, bz = math.min(maxW, 0.60), math.min(maxH, 0.25), math.min(maxHalfL * 0.4, 0.40)
	local minVol = ballastMass / TARGET_MAX_DENSITY_KG_M3
	if bx * by * bz < minVol then
		bx, by = maxW, maxH
		bz = math.clamp(minVol / math.max(bx * by, EPSILON), bz, maxHalfL * 0.6)
	end

	local selfUnitIzz = (bx * bx + bz * bz) / 12
	local neededEnd = targetIzz
		- (bodyIzz + bodyMass * (bodyCgZ - targetCgZ) ^ 2)
		- ballastMass * (selfUnitIzz + (ballastCgZ - targetCgZ) ^ 2)
	local dMax = math.min(
		math.max(maxHalfL + ballastCgZ - 0.5 * bz, 0),
		math.max(maxHalfL - ballastCgZ - 0.5 * bz, 0)
	)

	local mEnd, mCenter, arm, saturated = 0, ballastMass, 0, false
	if neededEnd > 0 and dMax > EPSILON then
		local defEnd = 0.40 * ballastMass
		if neededEnd <= 2 * defEnd * dMax * dMax then
			mEnd, arm = defEnd, math.sqrt(neededEnd / (2 * defEnd))
		elseif neededEnd <= ballastMass * dMax * dMax then
			arm, mEnd = dMax, neededEnd / (2 * dMax * dMax)
		else
			arm, mEnd, saturated = dMax, 0.5 * ballastMass, true
		end
		mCenter = math.max(0, ballastMass - 2 * mEnd)
	elseif neededEnd > 0 then
		saturated = true
	end

	local sizeVec = vector.create(bx, by, bz)
	writeBlock(out.front, mEnd, sizeVec, ballastCgY, ballastCgZ - arm)
	writeBlock(out.rear, mEnd, sizeVec, ballastCgY, ballastCgZ + arm)
	writeBlock(out.center, mCenter, sizeVec, ballastCgY, ballastCgZ)

	local zF, zR, zC = out.front.offset.z, out.rear.offset.z, out.center.offset.z
	local totalM = bodyMass + 2 * mEnd + mCenter
	local cgZ = (bodyMass * bodyCgZ + mEnd * zF + mEnd * zR + mCenter * zC) / totalM
	local selfIzzF = (sizeVec.x * sizeVec.x + sizeVec.z * sizeVec.z) / 12
	out.achievedMassKg, out.achievedCgZ_M, out.saturated = totalM, cgZ, saturated
	out.achievedCgY_M = (bodyMass * bodyCgY + ballastMass * out.center.offset.y) / totalM
	out.achievedIzzKgm2 = bodyIzz
		+ bodyMass * (bodyCgZ - cgZ) ^ 2
		+ mEnd * (selfIzzF + (zF - cgZ) ^ 2)
		+ mEnd * (selfIzzF + (zR - cgZ) ^ 2)
		+ mCenter * (selfIzzF + (zC - cgZ) ^ 2)
end

return table.freeze(InertiaBallast)
