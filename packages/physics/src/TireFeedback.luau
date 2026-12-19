--!strict
--!native
--!optimize 2

-- Pure SI tire audio and VFX feedback solver (zero hot-path table allocations).
-- Sources: docs/research/04-tires/17-audio-smoke-skidmarks-and-vfx.md,
-- 04-tires/07-rolling-resistance-surfaces-water.md, and 04-tires/08-contact-deformation-damage.md.

export type SprayKind = "None" | "Dust" | "Gravel" | "Mud" | "Snow" | "Water"

export type SurfaceFeedbackProfile = {
	squealScale: number,
	smokeScale: number,
	skidmarkScale: number,
	sparkScale: number,
	looseSprayScale: number,
	sprayKind: SprayKind,
}

export type FeedbackConfig = {
	tireWidthM: number,
	minLoadN: number,
	squealOnsetU: number,
	squealFullU: number,
	squealMinSlipSpeedMs: number,
	squealMaxPitchShift: number,
	smokeOnsetPowerW: number,
	smokeFullPowerW: number,
	smokeTempMinC: number,
	smokeTempFullC: number,
	smokeColdFloor: number,
	skidOnsetPowerW: number,
	skidFullPowerW: number,
	sprayRollMinSpeedMs: number,
	spraySlipMinSpeedMs: number,
	flatSparkThreshold: number,
	sparkMinSpeedMs: number,
}

export type FeedbackInput = {
	grounded: boolean,
	normalLoadN: number,
	fxN: number,
	fyN: number,
	vxMs: number,
	vyMs: number,
	slipVxMs: number,
	slipVyMs: number,
	saturationU: number,
	treadTempC: number,
	flatRatio: number,
	rimBottomedOut: boolean?,
	wetness: number,
	surfaceName: string?,
	tireWidthM: number?,
}

export type FeedbackOutput = {
	slipSpeedMs: number,
	slipPowerW: number,
	squealVolume: number,
	squealPitchShift: number,
	scrubVolume: number,
	smokeRate: number,
	skidmarkOpacity: number,
	skidmarkWidthMeters: number,
	surfaceSprayIntensity: number,
	sprayKind: SprayKind,
	rimSparkIntensity: number,
}

local function mk(sq: number, sm: number, sk: number, sp: number, ls: number, k: SprayKind)
	return table.freeze({
		squealScale = sq,
		smokeScale = sm,
		skidmarkScale = sk,
		sparkScale = sp,
		looseSprayScale = ls,
		sprayKind = k,
	})
end

local ASPHALT, CONCRETE = mk(1, 1, 1, 1, 0, "None"), mk(0.95, 1, 0.95, 1, 0, "None")
local COBBLE, ROCK = mk(0.55, 0.75, 0.7, 0.9, 0.15, "Dust"), mk(0.45, 0.7, 0.65, 0.95, 0.15, "Dust")
local METAL, WOOD = mk(0.6, 0.65, 0.45, 1, 0, "None"), mk(0.25, 0.35, 0.35, 0, 0.05, "Dust")
local DIRT, GRAVEL = mk(0, 0, 0.35, 0, 1, "Dust"), mk(0, 0, 0.3, 0, 1, "Gravel")
local GRASS, ICE = mk(0, 0, 0.25, 0, 0.8, "Dust"), mk(0, 0, 0.05, 0, 0.2, "Snow")
local DEFAULT_SURF = mk(0.85, 0.85, 0.85, 0.85, 0, "None")

local SURFACES: { [string]: SurfaceFeedbackProfile } = table.freeze({
	Asphalt = ASPHALT,
	Concrete = CONCRETE,
	Pavement = CONCRETE,
	Cobblestone = COBBLE,
	Brick = COBBLE,
	Slate = ROCK,
	Rock = ROCK,
	Basalt = ROCK,
	Metal = METAL,
	DiamondPlate = METAL,
	Wood = WOOD,
	WoodPlanks = WOOD,
	Dirt = DIRT,
	Ground = DIRT,
	Gravel = GRAVEL,
	Pebble = GRAVEL,
	Grass = GRASS,
	LeafyGrass = GRASS,
	Sand = mk(0, 0, 0.3, 0, 1, "Dust"),
	Mud = mk(0, 0, 0.4, 0, 1, "Mud"),
	Snow = mk(0, 0, 0.25, 0, 0.9, "Snow"),
	Ice = ICE,
	Glacier = ICE,
	Water = mk(0, 0, 0, 0, 1, "Water"),
	Default = DEFAULT_SURF,
})

-- Reference passenger-car thresholds (04-tires/17 §17.2, 245/40 R18).
local DEFAULT_CONFIG: FeedbackConfig = table.freeze({
	tireWidthM = 0.245,
	minLoadN = 500,
	squealOnsetU = 0.75,
	squealFullU = 1.60,
	squealMinSlipSpeedMs = 1.5,
	squealMaxPitchShift = 0.18,
	smokeOnsetPowerW = 15000,
	smokeFullPowerW = 50000,
	smokeTempMinC = 70,
	smokeTempFullC = 140,
	smokeColdFloor = 0.20,
	skidOnsetPowerW = 3000,
	skidFullPowerW = 25000,
	sprayRollMinSpeedMs = 4.0,
	spraySlipMinSpeedMs = 2.0,
	flatSparkThreshold = 0.85,
	sparkMinSpeedMs = 3.0,
})

local SMOKE_RISE_TAU_S, SMOKE_DECAY_TAU_S = 0.25, 0.35
local SQUEAL_FULL_V, SQUEAL_PITCH_FULL_V, SCRUB_ONSET_V, SCRUB_FULL_V = 4.0, 16.0, 8.0, 20.0
local SPRAY_ROLL_FULL_V, SPRAY_SLIP_FULL_V, SPARK_FULL_V = 28.0, 14.0, 20.0

local function fo(v: number, fb: number): number
	return if v ~= v or v == math.huge or v == -math.huge then fb else v
end

local function ss(e0: number, e1: number, x: number): number
	if e1 <= e0 then
		return if x >= e1 then 1 else 0
	end
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function zeroOutput(out: FeedbackOutput)
	out.slipSpeedMs, out.slipPowerW = 0, 0
	out.squealVolume, out.squealPitchShift, out.scrubVolume = 0, 0, 0
	out.smokeRate, out.skidmarkOpacity, out.skidmarkWidthMeters = 0, 0, 0
	out.surfaceSprayIntensity, out.sprayKind, out.rimSparkIntensity = 0, "None", 0
end

local TireFeedback = {}
TireFeedback.DEFAULT_CONFIG = DEFAULT_CONFIG
TireFeedback.SURFACES = SURFACES

function TireFeedback.newOutput(): FeedbackOutput
	local out = ({} :: any) :: FeedbackOutput
	zeroOutput(out)
	return out
end

function TireFeedback.getSurfaceProfile(surfaceName: string?): SurfaceFeedbackProfile
	if surfaceName == nil or surfaceName == "" then
		return ASPHALT
	end
	return SURFACES[surfaceName] or DEFAULT_SURF
end

-- Exact exponential smoke thermal lag (FPS-invariant across 20/60/120/240 Hz).
function TireFeedback.stepSmokeLag(
	currentSmoke: number,
	targetSmoke: number,
	dt: number,
	riseTauSec: number?,
	decayTauSec: number?
): number
	local cur, tgt, safeDt =
		math.clamp(fo(currentSmoke, 0), 0, 1), math.clamp(fo(targetSmoke, 0), 0, 1), fo(dt, 0)
	if safeDt <= 0 then
		return cur
	end
	local rawTau = if tgt >= cur
		then (riseTauSec or SMOKE_RISE_TAU_S)
		else (decayTauSec or SMOKE_DECAY_TAU_S)
	local tau = math.max(fo(rawTau, SMOKE_RISE_TAU_S), 1e-4)
	return math.clamp(cur + (tgt - cur) * (1 - math.exp(-safeDt / tau)), 0, 1)
end

-- Zero-allocation hot-path solver writing all audio/VFX drivers into `out`.
function TireFeedback.solveInto(cfg: FeedbackConfig, input: FeedbackInput, out: FeedbackOutput)
	local fz = fo(input.normalLoadN, 0)
	if not input.grounded or fz <= 0 then
		zeroOutput(out)
		return
	end

	local surf = TireFeedback.getSurfaceProfile(input.surfaceName)
	local fx, fy, vx, vy = fo(input.fxN, 0), fo(input.fyN, 0), fo(input.vxMs, 0), fo(input.vyMs, 0)
	local vsx, vsy = fo(input.slipVxMs, 0), fo(input.slipVyMs, 0)
	local satU, treadTempC = math.max(fo(input.saturationU, 0), 0), fo(input.treadTempC, 25)
	local flat, wetness =
		math.clamp(fo(input.flatRatio, 0), 0, 1), math.clamp(fo(input.wetness, 0), 0, 1)

	local groundSpeed = math.sqrt(vx * vx + vy * vy)
	local slipSpeed = math.sqrt(vsx * vsx + vsy * vsy)
	local slipPowerW = math.abs(fx * vsx + fy * vsy)
	local loadGate = ss(0, math.max(fo(cfg.minLoadN, 500), 1), fz)

	-- Squeal: dry stick-slip on paved surfaces; suppressed on dirt/grass/snow and drenched roads.
	local wetSqueal = 1 - ss(0.15, 0.85, wetness)
	local sqMinV = math.max(fo(cfg.squealMinSlipSpeedMs, 1.5), 0)
	local sqSat = ss(fo(cfg.squealOnsetU, 0.75), fo(cfg.squealFullU, 1.60), satU)
	local sqSpd = ss(sqMinV, math.max(SQUEAL_FULL_V, sqMinV + 0.1), slipSpeed)
	local squealVol = math.clamp(sqSat * sqSpd * loadGate * surf.squealScale * wetSqueal, 0, 1)
	local pitchMax = math.max(fo(cfg.squealMaxPitchShift, 0.18), 0)
	local pitchGain = ss(sqMinV, math.max(SQUEAL_PITCH_FULL_V, sqMinV + 0.5), slipSpeed)
	local squealPitchShift = if squealVol > 0 then pitchMax * pitchGain else 0

	-- Low-frequency scrub: high-speed lock-up/burnout or granular sliding on loose/wet surfaces.
	local hiScrub = ss(SCRUB_ONSET_V, SCRUB_FULL_V, slipSpeed)
	local loScrub = (1 - surf.squealScale * wetSqueal) * ss(0.5, 1.3, satU) * ss(2, 10, slipSpeed)
	local scrubVol = math.clamp(math.max(hiScrub, loScrub) * loadGate, 0, 1)

	-- Smoke: coupled to slip dissipation power and tread temperature (suppressed on loose/wet).
	local smPow = ss(fo(cfg.smokeOnsetPowerW, 15000), fo(cfg.smokeFullPowerW, 50000), slipPowerW)
	local smTmp = ss(fo(cfg.smokeTempMinC, 70), fo(cfg.smokeTempFullC, 140), treadTempC)
	local coldFloor = math.clamp(fo(cfg.smokeColdFloor, 0.20), 0, 1)
	local smScale = (coldFloor + (1 - coldFloor) * smTmp) * surf.smokeScale * (1 - 0.85 * wetness)
	local smokeRate = math.clamp(smPow * smScale * loadGate, 0, 1)

	-- Skidmarks: slip-power opacity in [0, 1] and physical tire width b.
	local skPow = ss(fo(cfg.skidOnsetPowerW, 3000), fo(cfg.skidFullPowerW, 25000), slipPowerW)
	local skidOpacity =
		math.clamp(skPow * loadGate * surf.skidmarkScale * (1 - 0.55 * wetness), 0, 1)
	local rawW = if input.tireWidthM ~= nil then input.tireWidthM else cfg.tireWidthM
	local skidWidthM = if skidOpacity > 0 then math.max(fo(rawW, 0.245), 0.05) else 0

	-- Loose-surface & water spray: rolling (> 4 m/s) or wheelspin digging (> 2 m/s).
	local rollMin, slipMin = fo(cfg.sprayRollMinSpeedMs, 4.0), fo(cfg.spraySlipMinSpeedMs, 2.0)
	local rollSp = ss(rollMin, math.max(SPRAY_ROLL_FULL_V, rollMin + 0.5), groundSpeed)
	local digSp = ss(slipMin, math.max(SPRAY_SLIP_FULL_V, slipMin + 0.5), slipSpeed)
	local spSurf = math.max(surf.looseSprayScale, wetness)
	local spInt = math.clamp(math.max(rollSp * 0.75, digSp) * spSurf * loadGate, 0, 1)
	local spKind: SprayKind = "None"
	if spInt > 0 then
		spKind = if wetness > surf.looseSprayScale or surf.sprayKind == "None"
			then "Water"
			else surf.sprayKind
	end

	-- Rim sparks: only when flat (> 0.85) or rim-bottomed, moving (> 3 m/s), on hard surfaces.
	local flatTh = math.clamp(fo(cfg.flatSparkThreshold, 0.85), 0.1, 0.99)
	local rimSpeed, spMinV =
		math.max(groundSpeed, slipSpeed), math.max(fo(cfg.sparkMinSpeedMs, 3), 0)
	local rimSpark = 0
	if
		(flat > flatTh or input.rimBottomedOut == true)
		and surf.sparkScale > 0
		and rimSpeed > spMinV
	then
		local flatSc = if input.rimBottomedOut == true
			then 1
			else 0.4 + 0.6 * math.clamp((flat - flatTh) / (1 - flatTh), 0, 1)
		local spdSc = ss(spMinV, math.max(SPARK_FULL_V, spMinV + 0.5), rimSpeed)
		rimSpark =
			math.clamp(flatSc * spdSc * loadGate * surf.sparkScale * (1 - 0.35 * wetness), 0, 1)
	end

	out.slipSpeedMs, out.slipPowerW = slipSpeed, slipPowerW
	out.squealVolume, out.squealPitchShift, out.scrubVolume = squealVol, squealPitchShift, scrubVol
	out.smokeRate, out.skidmarkOpacity, out.skidmarkWidthMeters = smokeRate, skidOpacity, skidWidthM
	out.surfaceSprayIntensity, out.sprayKind, out.rimSparkIntensity = spInt, spKind, rimSpark
end

function TireFeedback.solve(cfg: FeedbackConfig, input: FeedbackInput): FeedbackOutput
	local out = TireFeedback.newOutput()
	TireFeedback.solveInto(cfg, input, out)
	return out
end

return table.freeze(TireFeedback)
