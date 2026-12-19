--!strict
--!native
--!optimize 2

-- Physical tire carcass deflection model (pure SI, zero hot-path allocations).
-- Sources: docs/research/04-tires/01, 05, 06, 08-contact-deformation-damage, and 13.

export type DeformationConfig = {
	unloadedRadiusM: number,
	rimRadiusM: number,
	sectionWidthM: number,
	nominalPressurePa: number,
	verticalStiffnessNm: number,
	lateralStiffnessNm: number,
	longitudinalStiffnessNm: number,
	structuralStiffnessFraction: number,
	rimRubberThicknessM: number,
	rimStrikeRatio: number,
	rimStiffnessMultiplier: number,
	contactPatchLengthCoeff: number,
	visualMaxFlattenM: number,
	visualMaxLateralM: number,
	visualMaxWindupRad: number,
}

export type DeformationInput = {
	normalLoadN: number, -- vertical load Fz (N, >= 0)
	lateralForceN: number, -- wheel-frame Fy (N)
	longitudinalForceN: number, -- wheel-frame Fx (N)
	inflationPressurePa: number, -- gauge pressure p (Pa)
	flatRatio: number, -- puncture/flat damage state [0, 1]
}

export type DeformationOutput = {
	deltaZMeters: number,
	loadedRadiusMeters: number,
	effectiveRadiusMeters: number,
	contactHalfLengthMeters: number,
	deltaYMeters: number,
	deltaXMeters: number,
	windupRad: number,
	verticalStiffnessNm: number,
	rimBottomedOut: boolean,
	gripScale: number,
	rollingDragScale: number,
	corneringStiffnessScale: number,
	contactFlatten: number,
	sidewallBulge: number,
	lateralFlex: number,
	longitudinalWindup: number,
	flatRatio: number,
}

local MIN_PRESSURE_RATIO = 0
local MAX_PRESSURE_RATIO = 3.0
local MIN_SIDEWALL_M = 0.015
local MIN_RUBBER_M = 0.005
local MAX_WINDUP_RAD = 0.25

local function sanitize(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

-- Chrono Sedan PAC2002 (245/40 R18), Sport low-profile (245/30 R20), OffRoad (315/70 R17).
local SEDAN_PRESET: DeformationConfig = table.freeze({
	unloadedRadiusM = 0.344,
	rimRadiusM = 0.2286,
	sectionWidthM = 0.245,
	nominalPressurePa = 220000,
	verticalStiffnessNm = 280835,
	lateralStiffnessNm = 143600,
	longitudinalStiffnessNm = 114300,
	structuralStiffnessFraction = 0.15,
	rimRubberThicknessM = 0.015,
	rimStrikeRatio = 0.80,
	rimStiffnessMultiplier = 20.0,
	contactPatchLengthCoeff = 0.65,
	visualMaxFlattenM = 0.045,
	visualMaxLateralM = 0.035,
	visualMaxWindupRad = 0.12,
})

local function buildPresets()
	local sport = table.clone(SEDAN_PRESET)
	sport.unloadedRadiusM = 0.3275
	sport.rimRadiusM = 0.2540
	sport.nominalPressurePa = 250000
	sport.verticalStiffnessNm = 330000
	sport.lateralStiffnessNm = 185000
	sport.longitudinalStiffnessNm = 145000
	sport.structuralStiffnessFraction = 0.20
	sport.rimRubberThicknessM = 0.012
	sport.rimStrikeRatio = 0.78
	sport.rimStiffnessMultiplier = 25.0
	sport.visualMaxFlattenM = 0.035
	sport.visualMaxLateralM = 0.028
	sport.visualMaxWindupRad = 0.10

	local offRoad = table.clone(SEDAN_PRESET)
	offRoad.unloadedRadiusM = 0.4364
	offRoad.rimRadiusM = 0.2159
	offRoad.sectionWidthM = 0.315
	offRoad.nominalPressurePa = 240000
	offRoad.verticalStiffnessNm = 210000
	offRoad.lateralStiffnessNm = 105000
	offRoad.longitudinalStiffnessNm = 92000
	offRoad.structuralStiffnessFraction = 0.18
	offRoad.rimRubberThicknessM = 0.020
	offRoad.rimStrikeRatio = 0.82
	offRoad.rimStiffnessMultiplier = 18.0
	offRoad.visualMaxFlattenM = 0.050
	offRoad.visualMaxLateralM = 0.045
	offRoad.visualMaxWindupRad = 0.14

	return table.freeze({
		Sedan = SEDAN_PRESET,
		Sport = table.freeze(sport),
		OffRoad = table.freeze(offRoad),
	})
end

local TireDeformation = {}
TireDeformation.PRESETS = buildPresets()

function TireDeformation.newOutput(): DeformationOutput
	return {
		deltaZMeters = 0,
		loadedRadiusMeters = 0,
		effectiveRadiusMeters = 0,
		contactHalfLengthMeters = 0,
		deltaYMeters = 0,
		deltaXMeters = 0,
		windupRad = 0,
		verticalStiffnessNm = 0,
		rimBottomedOut = false,
		gripScale = 1,
		rollingDragScale = 1,
		corneringStiffnessScale = 1,
		contactFlatten = 0,
		sidewallBulge = 0,
		lateralFlex = 0,
		longitudinalWindup = 0,
		flatRatio = 0,
	}
end

function TireDeformation.solveInto(
	cfg: DeformationConfig,
	input: DeformationInput,
	out: DeformationOutput
)
	local r0 = math.max(sanitize(cfg.unloadedRadiusM, 0.344), 0.1)
	local rRim = math.min(math.max(sanitize(cfg.rimRadiusM, r0 - 0.1), 0.05), r0 - MIN_SIDEWALL_M)
	local sidewallH = r0 - rRim
	local rubberM =
		math.clamp(sanitize(cfg.rimRubberThicknessM, 0.015), MIN_RUBBER_M, sidewallH * 0.5)
	local maxDeltaZ = math.max(sidewallH - rubberM, MIN_RUBBER_M)
	local rimStart = math.min(
		sidewallH * math.clamp(sanitize(cfg.rimStrikeRatio, 0.8), 0.3, 0.95),
		maxDeltaZ * 0.95
	)

	local pNom = math.max(sanitize(cfg.nominalPressurePa, 220000), 10000)
	local kz0 = math.max(sanitize(cfg.verticalStiffnessNm, 280000), 1000)
	local ky0 = math.max(sanitize(cfg.lateralStiffnessNm, 140000), 1000)
	local kx0 = math.max(sanitize(cfg.longitudinalStiffnessNm, 110000), 1000)
	local structFrac = math.clamp(sanitize(cfg.structuralStiffnessFraction, 0.15), 0.02, 0.6)

	local fz = math.max(sanitize(input.normalLoadN, 0), 0)
	local fy, fx = sanitize(input.lateralForceN, 0), sanitize(input.longitudinalForceN, 0)
	local pressure = math.max(sanitize(input.inflationPressurePa, pNom), 0)
	local flat = math.clamp(sanitize(input.flatRatio, 0), 0, 1)

	local pRatio =
		math.clamp((pressure * (1 - flat)) / pNom, MIN_PRESSURE_RATIO, MAX_PRESSURE_RATIO)
	local flatStruct = 1 - 0.85 * flat
	local kzAir = math.max(kz0 * (structFrac * flatStruct + (1 - structFrac) * pRatio), 500)
	local kRim = kz0 * math.max(sanitize(cfg.rimStiffnessMultiplier, 20), 2)

	-- Flat-tire handling multipliers (04-tires/08 §8.4).
	local gripScale, rollingDragScale, corneringScale =
		1 - 0.60 * flat, 1 + 19.0 * flat, 1 - 0.85 * flat

	if fz <= 0 then
		out.deltaZMeters, out.loadedRadiusMeters, out.effectiveRadiusMeters = 0, r0, r0
		out.contactHalfLengthMeters, out.deltaYMeters, out.deltaXMeters, out.windupRad = 0, 0, 0, 0
		out.verticalStiffnessNm, out.rimBottomedOut = kzAir, false
		out.gripScale, out.rollingDragScale, out.corneringStiffnessScale =
			gripScale, rollingDragScale, corneringScale
		out.contactFlatten, out.sidewallBulge, out.lateralFlex, out.longitudinalWindup = 0, 0, 0, 0
		out.flatRatio = flat
		return
	end

	local rimStrikeForce = kzAir * rimStart
	local deltaZ, kzEff, rimBottomedOut = 0, kzAir, false
	if fz <= rimStrikeForce then
		deltaZ = fz / kzAir
	else
		kzEff = kzAir + kRim
		deltaZ = math.min(rimStart + (fz - rimStrikeForce) / kzEff, maxDeltaZ)
		rimBottomedOut = true
	end

	local loadedR = r0 - deltaZ
	local effectiveR = math.max(r0 - deltaZ * ((1 / 3) + (2 / 3) * flat), loadedR)
	local patchCoeff = math.clamp(sanitize(cfg.contactPatchLengthCoeff, 0.65), 0.2, 1.0)
	local contactHalfLen = patchCoeff * math.sqrt(math.max(0, 2 * r0 * deltaZ - deltaZ * deltaZ))

	local kyEff = math.max(ky0 * (0.25 * flatStruct + 0.75 * pRatio), 500)
	local kxEff = math.max(kx0 * (0.30 * flatStruct + 0.70 * pRatio), 500)
	local deltaY = math.clamp(fy / kyEff, -sidewallH * 0.45, sidewallH * 0.45)
	local deltaX = math.clamp(fx / kxEff, -sidewallH * 0.35, sidewallH * 0.35)
	local windupRad = math.clamp(deltaX / math.max(loadedR, 0.05), -MAX_WINDUP_RAD, MAX_WINDUP_RAD)

	local visFlat = math.max(math.min(sanitize(cfg.visualMaxFlattenM, 0.045), maxDeltaZ), 0.005)
	local visLat = math.max(sanitize(cfg.visualMaxLateralM, 0.035), 0.005)
	local visWind = math.max(sanitize(cfg.visualMaxWindupRad, 0.12), 0.01)
	local contactFlatten = math.clamp(deltaZ / visFlat, 0, 1)
	local lowPressBoost = 1 - math.clamp(pRatio, 0, 1)

	out.deltaZMeters, out.loadedRadiusMeters, out.effectiveRadiusMeters =
		deltaZ, loadedR, effectiveR
	out.contactHalfLengthMeters = contactHalfLen
	out.deltaYMeters, out.deltaXMeters, out.windupRad = deltaY, deltaX, windupRad
	out.verticalStiffnessNm, out.rimBottomedOut = kzEff, rimBottomedOut
	out.gripScale, out.rollingDragScale, out.corneringStiffnessScale =
		gripScale, rollingDragScale, corneringScale
	out.contactFlatten = contactFlatten
	out.sidewallBulge =
		math.clamp(contactFlatten * (0.65 + 0.35 * lowPressBoost + 0.30 * flat), 0, 1)
	out.lateralFlex = math.clamp(deltaY / visLat, -1, 1)
	out.longitudinalWindup = math.clamp(windupRad / visWind, -1, 1)
	out.flatRatio = flat
end

function TireDeformation.solve(cfg: DeformationConfig, input: DeformationInput): DeformationOutput
	local out = TireDeformation.newOutput()
	TireDeformation.solveInto(cfg, input, out)
	return out
end

return table.freeze(TireDeformation)
