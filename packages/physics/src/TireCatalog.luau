--!strict
--!native
--!optimize 2

-- Frozen .tir-grounded tire compound and construction preset catalog (pure SI units).
-- Zero hot-path allocations; all presets and surface grip tables are deeply frozen.
-- Sources: docs/research/04-tires/07, 09, 10, 11, 16, 18, and 19
-- (Chrono Sedan_Pac02Tire.tir BSD-3, ISO 4000-1 / ETRTO, ISO 16992, EU 2020/740).

export type TirePresetId =
	"Street"
	| "Sport"
	| "SemiSlick"
	| "Slick"
	| "RallyGravel"
	| "OffRoadMud"
	| "HeavyTruck"
	| "RunFlat"

export type SurfaceId =
	"Asphalt"
	| "Concrete"
	| "WetAsphalt"
	| "Gravel"
	| "Dirt"
	| "Mud"
	| "Sand"
	| "Snow"
	| "Ice"

export type SurfaceGripMultipliers = {
	Asphalt: number,
	Concrete: number,
	WetAsphalt: number,
	Gravel: number,
	Dirt: number,
	Mud: number,
	Sand: number,
	Snow: number,
	Ice: number,
}

export type TireCatalogPreset = {
	id: TirePresetId,
	sizeCode: string,
	nominalRadiusM: number,
	rimRadiusM: number,
	sectionWidthM: number,
	aspectRatio: number,
	nominalLoadN: number,
	verticalStiffnessNm: number,
	verticalDampingNsM: number,
	wheelInertiaKgm2: number,
	muPeakDry: number,
	muSlideRatio: number,
	rollingResistance: number,
	initialTreadDepthM: number,
	voidRatio: number,
	optimalTempMinC: number,
	optimalTempC: number,
	optimalTempMaxC: number,
	minPressurePa: number,
	nominalPressurePa: number,
	maxPressurePa: number,
	runFlatSupported: boolean,
	flatStiffnessFraction: number,
	surfaceGripMultipliers: SurfaceGripMultipliers,
}

local INCH_TO_METERS = 0.0254

local function fin(v: number, fb: number): number
	return if v - v == 0 then v else fb
end

-- Surface tuple order: Asphalt, Concrete, WetAsphalt, Gravel, Dirt, Mud, Sand, Snow, Ice.
local function surf(s: { number }): SurfaceGripMultipliers
	return table.freeze({
		Asphalt = s[1],
		Concrete = s[2],
		WetAsphalt = s[3],
		Gravel = s[4],
		Dirt = s[5],
		Mud = s[6],
		Sand = s[7],
		Snow = s[8],
		Ice = s[9],
	})
end

-- Packed builders keep .tir presets compact and immutable at require time (zero runtime cost).
-- geom = { R0, R_rim, width, AR, Fz0, Cz, Dz, Iw }
-- grip = { muDry, slideRatio, Crr, treadDepthM, voidRatio, tMinC, tOptC, tMaxC }
-- pres = { pMinPa, pNomPa, pMaxPa, runFlatFlag(0/1), flatStiffnessFrac }
local function build(
	id: TirePresetId,
	sizeCode: string,
	g: { number },
	c: { number },
	p: { number },
	s: { number }
): TireCatalogPreset
	return table.freeze({
		id = id,
		sizeCode = sizeCode,
		nominalRadiusM = g[1],
		rimRadiusM = g[2],
		sectionWidthM = g[3],
		aspectRatio = g[4],
		nominalLoadN = g[5],
		verticalStiffnessNm = g[6],
		verticalDampingNsM = g[7],
		wheelInertiaKgm2 = g[8],
		muPeakDry = c[1],
		muSlideRatio = c[2],
		rollingResistance = c[3],
		initialTreadDepthM = c[4],
		voidRatio = c[5],
		optimalTempMinC = c[6],
		optimalTempC = c[7],
		optimalTempMaxC = c[8],
		minPressurePa = p[1],
		nominalPressurePa = p[2],
		maxPressurePa = p[3],
		runFlatSupported = p[4] >= 0.5,
		flatStiffnessFraction = p[5],
		surfaceGripMultipliers = surf(s),
	})
end

local PRESETS: { [string]: TireCatalogPreset } = table.freeze({
	-- 205/55 R16 Touring / Daily Sedan (ETRTO R0 = 0.3160 m, EU Class C rolling resistance).
	Street = build(
		"Street",
		"205/55 R16",
		{ 0.3160, 0.2032, 0.205, 0.55, 4400, 235000, 1800, 0.90 },
		{ 0.95, 0.82, 0.0080, 0.0080, 0.32, 35, 55, 80 },
		{ 160000, 220000, 300000, 0, 0.15 },
		{ 1.00, 0.97, 0.76, 0.65, 0.60, 0.42, 0.50, 0.32, 0.12 }
	),
	-- 245/40 R18 UHP Summer (Chrono Sedan_Pac02Tire.tir: R0 = 0.344 m, Cz = 280,835 N/m).
	Sport = build(
		"Sport",
		"245/40 R18",
		{ 0.3440, 0.2286, 0.245, 0.40, 4850, 280835, 2000, 1.05 },
		{ 1.08, 0.80, 0.0100, 0.0075, 0.28, 55, 75, 95 },
		{ 170000, 220000, 320000, 0, 0.15 },
		{ 1.00, 0.98, 0.72, 0.60, 0.55, 0.36, 0.45, 0.22, 0.10 }
	),
	-- 265/35 R18 Track Day / 200 TW Semi-Slick (ETRTO R0 = 0.3214 m, 18% void ratio).
	SemiSlick = build(
		"SemiSlick",
		"265/35 R18",
		{ 0.3214, 0.2286, 0.265, 0.35, 5200, 325000, 2100, 1.10 },
		{ 1.24, 0.76, 0.0115, 0.0050, 0.18, 70, 85, 105 },
		{ 160000, 210000, 290000, 0, 0.18 },
		{ 1.00, 0.98, 0.58, 0.48, 0.42, 0.26, 0.36, 0.14, 0.08 }
	),
	-- 305/30 R18 GT Racing Slick (0% grooves, 80-110 C window, high dry grip).
	Slick = build(
		"Slick",
		"305/30 R18",
		{ 0.3201, 0.2286, 0.305, 0.30, 5600, 360000, 2200, 1.15 },
		{ 1.55, 0.72, 0.0130, 0.0, 0.0, 80, 95, 110 },
		{ 140000, 190000, 260000, 0, 0.20 },
		{ 1.00, 0.98, 0.28, 0.34, 0.30, 0.16, 0.25, 0.10, 0.06 }
	),
	-- 205/65 R15 Reinforced Gravel Rally Tire (ETRTO R0 = 0.3238 m, open rally blocks).
	RallyGravel = build(
		"RallyGravel",
		"205/65 R15",
		{ 0.3238, 0.1905, 0.205, 0.65, 4500, 245000, 2100, 1.15 },
		{ 0.92, 0.87, 0.0140, 0.0110, 0.38, 45, 65, 90 },
		{ 140000, 200000, 280000, 0, 0.22 },
		{ 0.95, 0.92, 0.78, 0.92, 0.88, 0.64, 0.68, 0.45, 0.18 }
	),
	-- 315/70 R17 Mud-Terrain 4x4 (ETRTO R0 = 0.4364 m, 16 mm lugs, air-down to 80 kPa).
	OffRoadMud = build(
		"OffRoadMud",
		"315/70 R17",
		{ 0.4364, 0.2159, 0.315, 0.70, 7500, 210000, 2300, 2.80 },
		{ 0.84, 0.88, 0.0190, 0.0160, 0.50, 30, 50, 75 },
		{ 80000, 240000, 350000, 0, 0.18 },
		{ 0.90, 0.88, 0.68, 0.85, 0.86, 0.76, 0.74, 0.42, 0.14 }
	),
	-- 295/80 R22.5 Commercial Truck & Bus Radial (8.25 bar, 35 kN load, 950 kN/m Cz).
	HeavyTruck = build(
		"HeavyTruck",
		"295/80 R22.5",
		{ 0.5218, 0.2858, 0.295, 0.80, 35000, 950000, 4500, 14.0 },
		{ 0.74, 0.84, 0.0055, 0.0150, 0.30, 35, 55, 85 },
		{ 650000, 825000, 950000, 0, 0.25 },
		{ 1.00, 0.96, 0.66, 0.62, 0.56, 0.38, 0.42, 0.28, 0.10 }
	),
	-- 245/40 R18 Self-Supporting Run-Flat (ISO 16992, reinforced sidewall, 42% zero-p Cz).
	RunFlat = build(
		"RunFlat",
		"245/40 R18",
		{ 0.3266, 0.2286, 0.245, 0.40, 4900, 315000, 2200, 1.22 },
		{ 1.02, 0.78, 0.0110, 0.0075, 0.28, 45, 65, 90 },
		{ 180000, 240000, 320000, 1, 0.42 },
		{ 1.00, 0.97, 0.73, 0.60, 0.55, 0.37, 0.46, 0.26, 0.11 }
	),
})

local PRESET_IDS: { TirePresetId } = {
	"Street",
	"Sport",
	"SemiSlick",
	"Slick",
	"RallyGravel",
	"OffRoadMud",
	"HeavyTruck",
	"RunFlat",
}
table.freeze(PRESET_IDS)

local TireCatalog = {}
TireCatalog.PRESETS = PRESETS
TireCatalog.PRESET_IDS = PRESET_IDS

function TireCatalog.tryGet(id: string): TireCatalogPreset?
	return PRESETS[id]
end

function TireCatalog.get(id: string): TireCatalogPreset
	return PRESETS[id] or PRESETS.Street
end

function TireCatalog.getSurfaceGripMultiplier(preset: TireCatalogPreset, surfaceId: string): number
	local mults = preset.surfaceGripMultipliers :: { [string]: number }
	local value = mults[surfaceId]
	return if value ~= nil then value else preset.surfaceGripMultipliers.Asphalt
end

function TireCatalog.computeSidewallHeightM(preset: TireCatalogPreset): number
	return math.max(0, preset.sectionWidthM * preset.aspectRatio)
end

-- Exact ETRTO outer radius R0 = R_rim + b * AR (04-tires/09 §9.2).
function TireCatalog.computeEtrtoRadiusM(
	sectionWidthM: number,
	aspectRatio: number,
	rimDiameterIn: number
): number
	local b = math.max(fin(sectionWidthM, 0), 0)
	local ar = math.max(fin(aspectRatio, 0), 0)
	return (math.max(fin(rimDiameterIn, 0), 0) * INCH_TO_METERS) * 0.5 + b * ar
end

-- Parses ISO/ETRTO metric size string (e.g. "245/40 R18") -> (widthM, sidewallM, nominalRadiusM).
function TireCatalog.parseMetricSize(spec: string): (number, number, number)
	local wStr, arStr, rimStr = string.match(spec, "(%d+)%s*/%s*(%d+)%s*[A-Za-z]+%s*(%d+%.?%d*)")
	if wStr == nil or arStr == nil or rimStr == nil then
		return 0, 0, 0
	end
	local wNum, arNum, rimNum = tonumber(wStr), tonumber(arStr), tonumber(rimStr)
	if wNum == nil or arNum == nil or rimNum == nil then
		return 0, 0, 0
	end
	local widthM = wNum * 0.001
	local sidewallM = widthM * (arNum * 0.01)
	return widthM, sidewallM, (rimNum * INCH_TO_METERS) * 0.5 + sidewallM
end

function TireCatalog.clampPressurePa(preset: TireCatalogPreset, pressurePa: number): number
	local p = fin(pressurePa, preset.nominalPressurePa)
	return math.clamp(
		p,
		if preset.runFlatSupported then 0 else preset.minPressurePa,
		preset.maxPressurePa
	)
end

return table.freeze(TireCatalog)
