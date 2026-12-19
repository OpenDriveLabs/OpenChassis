--!strict

-- Deeply frozen GTA VI Next-Gen vehicle physics preset profiles (pure SI).
-- References TireCatalog, SuspensionKinematics, Aerodynamics, Differential,
-- BrakeThermals, SteeringAssist, InertiaBallast, MagicFormula61, and tire dynamics modules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Aero, Brakes, Diff = Physics.Aerodynamics, Physics.BrakeThermals, Physics.Differential
local Ballast, MF61, Steer = Physics.InertiaBallast, Physics.MagicFormula61, Physics.SteeringAssist
local Kin, Catalog, Deform =
	Physics.SuspensionKinematics, Physics.TireCatalog, Physics.TireDeformation
local Env, Feedback, Relax, Thermal =
	Physics.TireEnveloping, Physics.TireFeedback, Physics.TireRelaxation, Physics.TireThermal

export type TireModelId = "Pacejka" | "MF61"
export type NextGenPresetId = "Default" | "SedanGT" | "SportsGT" | "OffRoad4x4"

export type NextGenPreset = {
	id: NextGenPresetId,
	tireModel: TireModelId,
	frontKinematics: Physics.KinematicsConfig,
	rearKinematics: Physics.KinematicsConfig,
	tireCatalog: Physics.TireCatalogPreset,
	tireThermal: Physics.ThermalConfig,
	tireDeformation: Physics.DeformationConfig,
	tireEnveloping: Physics.EnvelopingConfig,
	tireFeedback: Physics.FeedbackConfig,
	tireRelaxation: Physics.RelaxationParams,
	mf61: Physics.TireCoefficients,
	aero: Physics.AeroTune,
	frontDiff: Physics.AxleDiffTune,
	rearDiff: Physics.AxleDiffTune,
	centerDiff: Physics.CenterDiffTune,
	frontRotor: Physics.RotorThermalTune,
	rearRotor: Physics.RotorThermalTune,
	ebd: Physics.EbdBrakeTune,
	steeringAssist: Physics.SteeringAssistTune,
	massSpec: Physics.ChassisMassSpec,
	ambientTempC: number,
	thermalGripAuthority: number,
	brakeFadeAuthority: number,
	ebdBlend: number,
	useKinematicsCamber: boolean,
	useKinematicsToe: boolean,
}

local function patch<T>(base: T, overrides: { [string]: any }): T
	local copy = table.clone(base :: any)
	for key, value in overrides do
		copy[key] = value
	end
	return (table.freeze(copy) :: any) :: T
end

local function patchMf61(overrides: { [string]: number }): Physics.TireCoefficients
	local copy = table.clone(MF61.SEDAN_PAC02 :: any)
	for key, value in overrides do
		copy[key] = value
	end
	return MF61.prepare(copy)
end

-- Default: everyday AWD street sedan; subtle safe enhancement preserving DriveBench parity.
local DEFAULT_PRESET: NextGenPreset = table.freeze({
	id = "Default" :: NextGenPresetId,
	tireModel = "Pacejka" :: TireModelId,
	frontKinematics = Kin.PRESETS.DoubleWishbone,
	rearKinematics = Kin.PRESETS.MultiLink,
	tireCatalog = Catalog.get("Street"),
	tireThermal = Thermal.PRESETS.Street,
	tireDeformation = Deform.PRESETS.Sedan,
	tireEnveloping = Env.PRESETS.Sedan,
	tireFeedback = Feedback.DEFAULT_CONFIG,
	tireRelaxation = Relax.SEDAN_PARAMS,
	mf61 = MF61.SEDAN_PAC02,
	aero = Aero.PRESETS.Sedan,
	frontDiff = Diff.PRESETS.Open,
	rearDiff = Diff.PRESETS.Open,
	centerDiff = patch(Diff.CENTER_PRESETS.AWDSport, {
		staticFrontBias = 0.55,
		minFrontBias = 0.35,
		maxFrontBias = 0.70,
		viscousCouplingNms = 12.0,
		activeSlipGain = 0.45,
		preloadTorqueNm = 30.0,
		maxTransferTorqueNm = 3000.0,
	}),
	frontRotor = Brakes.PRESETS.Street,
	rearRotor = Brakes.PRESETS.Street,
	ebd = Brakes.EBD_SEDAN_PRESET,
	steeringAssist = Steer.PRESETS.Gamepad,
	massSpec = Ballast.PRESETS.Sedan,
	ambientTempC = 20.0,
	thermalGripAuthority = 0.10,
	brakeFadeAuthority = 0.15,
	ebdBlend = 0.35,
	useKinematicsCamber = true,
	useKinematicsToe = true,
})

-- SedanGT: full MF61 + Sport 245/40 R18 tire + Torsen LSD + Sports aero.
local SEDAN_GT_PRESET: NextGenPreset = patch(DEFAULT_PRESET, {
	id = "SedanGT",
	tireModel = "MF61",
	tireCatalog = Catalog.get("Sport"),
	tireThermal = Thermal.PRESETS.Sport,
	aero = Aero.PRESETS.Sports,
	frontDiff = Diff.PRESETS.Torsen,
	rearDiff = Diff.PRESETS.Torsen,
	centerDiff = Diff.CENTER_PRESETS.AWDSport,
	frontRotor = Brakes.PRESETS.Sport,
	rearRotor = Brakes.PRESETS.Sport,
	thermalGripAuthority = 1.0,
	brakeFadeAuthority = 1.0,
	ebdBlend = 1.0,
})

-- SportsGT: full MF61 + SemiSlick + GTTrack downforce + ClutchLSD + CarbonCeramic brakes.
local SPORTS_GT_PRESET: NextGenPreset = patch(SEDAN_GT_PRESET, {
	id = "SportsGT",
	tireCatalog = Catalog.get("SemiSlick"),
	tireThermal = patch(Thermal.PRESETS.Sport, {
		rollingResistanceCoeff = 0.0115,
		optimalTempC = 85.0,
		coldSpreadC = 35.0,
		hotSpreadC = 30.0,
		minThermalGripMult = 0.65,
		wearRatePerJoule = 1.6e-7,
		initialTreadDepthM = 0.0050,
		grooveDrainageFactor = 0.30,
		wetRetention = 0.58,
		coldPressurePa = 210000,
	}),
	tireDeformation = Deform.PRESETS.Sport,
	tireEnveloping = Env.PRESETS.Sport,
	tireFeedback = patch(Feedback.DEFAULT_CONFIG, { tireWidthM = 0.265 }),
	tireRelaxation = patch(Relax.SEDAN_PARAMS, {
		radius = 0.3214,
		verticalStiffness = 325000,
		slipStiffnessX = 138000,
		corneringStiffness = 94000,
		muPeak = 1.24,
		muSlideRatio = 0.76,
		nominalLoad = 5200,
		relaxX = 0.88,
		relaxY = 0.46,
		rollingResistance = 0.0115,
		wheelInertia = 1.10,
	}),
	mf61 = patchMf61({
		FNOMIN = 5200,
		UNLOADED_RADIUS = 0.3214,
		VERTICAL_STIFFNESS = 325000,
		NOMPRES = 210000,
		INFLPRES = 210000,
		LMUX = 1.15,
		LMUY = 1.18,
		LKX = 1.15,
		LKY = 1.18,
	}),
	aero = Aero.PRESETS.GTTrack,
	frontDiff = Diff.PRESETS.ClutchLSD1Way,
	rearDiff = Diff.PRESETS.ClutchLSD15Way,
	frontRotor = Brakes.PRESETS.CarbonCeramic,
	rearRotor = Brakes.PRESETS.CarbonCeramic,
	ebd = patch(Brakes.EBD_SEDAN_PRESET, {
		wheelbaseM = 2.65,
		cgToRearAxleM = 1.272,
		cgHeightM = 0.45,
		staticFrontBias = 0.62,
		maxServiceBrakeTorqueNm = 6400.0,
		maxHandbrakeTorqueNm = 3400.0,
	}),
	steeringAssist = patch(Steer.PRESETS.Gamepad, {
		wheelbaseM = 2.65,
		targetLateralAccelG = 1.35,
		peakSlipAngleDeg = 7.0,
		turnInRatePerSec = 9.0,
		returnRatePerSec = 12.0,
	}),
	massSpec = Ballast.PRESETS.Sports,
})

-- OffRoad4x4: SolidAxle front/rear + OffRoadMud 315/70 R17 + Locked differentials.
local OFFROAD_PRESET: NextGenPreset = patch(SEDAN_GT_PRESET, {
	id = "OffRoad4x4",
	tireModel = "Pacejka",
	frontKinematics = Kin.PRESETS.SolidAxle,
	rearKinematics = Kin.PRESETS.SolidAxle,
	tireCatalog = Catalog.get("OffRoadMud"),
	tireThermal = patch(Thermal.PRESETS.Street, {
		rollingResistanceCoeff = 0.0190,
		optimalTempC = 50.0,
		minThermalGripMult = 0.84,
		initialTreadDepthM = 0.0160,
		grooveDrainageFactor = 0.65,
		wetRetention = 0.68,
		coldPressurePa = 240000,
	}),
	tireDeformation = Deform.PRESETS.OffRoad,
	tireEnveloping = Env.PRESETS.OffRoad,
	tireFeedback = patch(Feedback.DEFAULT_CONFIG, { tireWidthM = 0.315 }),
	tireRelaxation = patch(Relax.SEDAN_PARAMS, {
		radius = 0.4364,
		verticalStiffness = 210000,
		slipStiffnessX = 88000,
		corneringStiffness = 58000,
		muPeak = 0.84,
		muSlideRatio = 0.88,
		nominalLoad = 7500,
		relaxX = 1.15,
		relaxY = 0.68,
		rollingResistance = 0.0190,
		wheelInertia = 2.80,
	}),
	mf61 = patchMf61({
		FNOMIN = 7500,
		UNLOADED_RADIUS = 0.4364,
		VERTICAL_STIFFNESS = 210000,
		NOMPRES = 240000,
		INFLPRES = 240000,
		LMUX = 0.80,
		LMUY = 0.80,
		LKX = 0.82,
		LKY = 0.80,
	}),
	aero = patch(Aero.PRESETS.Sedan, {
		cdA = 1.15,
		clAFront = 0.16,
		clARear = 0.24,
		sideForceArea = 7.2,
		yawMomentArmM = 0.40,
		refRideHeightM = 0.28,
		maxGroundEffectGain = 1.2,
	}),
	frontDiff = Diff.PRESETS.Locked,
	rearDiff = Diff.PRESETS.Locked,
	centerDiff = patch(Diff.CENTER_PRESETS.AWDSport, {
		staticFrontBias = 0.50,
		minFrontBias = 0.40,
		maxFrontBias = 0.60,
		viscousCouplingNms = 45.0,
		activeSlipGain = 0.50,
		preloadTorqueNm = 250.0,
		maxTransferTorqueNm = 8000.0,
		axleInertiaKgm2 = 4.0,
	}),
	frontRotor = Brakes.PRESETS.Street,
	rearRotor = Brakes.PRESETS.Street,
	ebd = patch(Brakes.EBD_SEDAN_PRESET, {
		wheelbaseM = 2.95,
		cgToRearAxleM = 1.593,
		cgHeightM = 0.72,
		staticFrontBias = 0.62,
		ebdAuthority = 0.85,
		minFrontBias = 0.52,
		maxFrontBias = 0.82,
		maxServiceBrakeTorqueNm = 6200.0,
		maxHandbrakeTorqueNm = 3800.0,
	}),
	steeringAssist = patch(Steer.PRESETS.Gamepad, {
		wheelbaseM = 2.95,
		targetLateralAccelG = 0.75,
		peakSlipAngleDeg = 9.0,
		turnInRatePerSec = 6.0,
	}),
	massSpec = Ballast.PRESETS.SUV,
})

local PRESETS: { [string]: NextGenPreset } = table.freeze({
	Default = DEFAULT_PRESET,
	SedanGT = SEDAN_GT_PRESET,
	SportsGT = SPORTS_GT_PRESET,
	OffRoad4x4 = OFFROAD_PRESET,
})

local PRESET_IDS: { NextGenPresetId } = { "Default", "SedanGT", "SportsGT", "OffRoad4x4" }
table.freeze(PRESET_IDS)

local NextGenPresets = {}
NextGenPresets.PRESETS = PRESETS
NextGenPresets.PRESET_IDS = PRESET_IDS

function NextGenPresets.tryGet(tuneId: string): NextGenPreset?
	return PRESETS[tuneId]
end

function NextGenPresets.get(tuneId: string): NextGenPreset
	return PRESETS[tuneId] or DEFAULT_PRESET
end

function NextGenPresets.list(): { NextGenPresetId }
	return PRESET_IDS
end

return table.freeze(NextGenPresets)
