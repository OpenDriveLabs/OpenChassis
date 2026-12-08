--!strict
--!native
--!optimize 2

export type TireCompoundId = "Street" | "Sport" | "SemiSlick" | "Slick" | "Drift" | "OffRoad"

export type SurfaceProperties = {
	dryGripScale: number,
	wetGripScale: number,
	stiffnessScale: number,
	rollingScale: number,
	offRoadBias: number,
}

export type CompoundPreset = {
	gripScale: number,
	wetRetention: number,
	offRoadBonus: number,
	stiffnessScale: number,
}

export type ResolvedSurfaceGrip = {
	gripScale: number,
	stiffnessScale: number,
	rollingScale: number,
}

local SURFACES: { [string]: SurfaceProperties } = table.freeze({
	Asphalt = {
		dryGripScale = 1.00,
		wetGripScale = 0.72,
		stiffnessScale = 1.00,
		rollingScale = 1.00,
		offRoadBias = 0.0,
	},
	Concrete = {
		dryGripScale = 0.96,
		wetGripScale = 0.70,
		stiffnessScale = 0.98,
		rollingScale = 1.05,
		offRoadBias = 0.0,
	},
	Cobblestone = {
		dryGripScale = 0.88,
		wetGripScale = 0.62,
		stiffnessScale = 0.88,
		rollingScale = 1.35,
		offRoadBias = 0.15,
	},
	Gravel = {
		dryGripScale = 0.72,
		wetGripScale = 0.56,
		stiffnessScale = 0.70,
		rollingScale = 1.85,
		offRoadBias = 0.75,
	},
	Dirt = {
		dryGripScale = 0.68,
		wetGripScale = 0.50,
		stiffnessScale = 0.65,
		rollingScale = 2.00,
		offRoadBias = 0.85,
	},
	Grass = {
		dryGripScale = 0.56,
		wetGripScale = 0.38,
		stiffnessScale = 0.55,
		rollingScale = 2.40,
		offRoadBias = 0.80,
	},
	Sand = {
		dryGripScale = 0.52,
		wetGripScale = 0.45,
		stiffnessScale = 0.48,
		rollingScale = 3.20,
		offRoadBias = 1.00,
	},
	Mud = {
		dryGripScale = 0.44,
		wetGripScale = 0.30,
		stiffnessScale = 0.42,
		rollingScale = 3.60,
		offRoadBias = 1.00,
	},
	Snow = {
		dryGripScale = 0.38,
		wetGripScale = 0.28,
		stiffnessScale = 0.45,
		rollingScale = 2.60,
		offRoadBias = 0.90,
	},
	Ice = {
		dryGripScale = 0.22,
		wetGripScale = 0.14,
		stiffnessScale = 0.32,
		rollingScale = 0.85,
		offRoadBias = 0.20,
	},
	Default = {
		dryGripScale = 0.92,
		wetGripScale = 0.66,
		stiffnessScale = 0.92,
		rollingScale = 1.10,
		offRoadBias = 0.10,
	},
})

local COMPOUNDS: { [string]: CompoundPreset } = table.freeze({
	Street = { gripScale = 0.92, wetRetention = 0.92, offRoadBonus = 0.08, stiffnessScale = 0.92 },
	Sport = { gripScale = 1.02, wetRetention = 0.84, offRoadBonus = 0.02, stiffnessScale = 1.02 },
	SemiSlick = {
		gripScale = 1.12,
		wetRetention = 0.68,
		offRoadBonus = -0.08,
		stiffnessScale = 1.12,
	},
	Slick = { gripScale = 1.24, wetRetention = 0.48, offRoadBonus = -0.22, stiffnessScale = 1.22 },
	Drift = { gripScale = 0.86, wetRetention = 0.78, offRoadBonus = 0.00, stiffnessScale = 0.85 },
	OffRoad = { gripScale = 0.88, wetRetention = 0.95, offRoadBonus = 0.45, stiffnessScale = 0.84 },
})

local SurfaceMap = {}

local DEFAULT_SURFACE: SurfaceProperties = {
	dryGripScale = 0.92,
	wetGripScale = 0.66,
	stiffnessScale = 0.92,
	rollingScale = 1.10,
	offRoadBias = 0.10,
}
local DEFAULT_COMPOUND: CompoundPreset = {
	gripScale = 1.02,
	wetRetention = 0.84,
	offRoadBonus = 0.02,
	stiffnessScale = 1.02,
}

function SurfaceMap.resolveInto(
	surfaceName: string,
	wetness: number,
	compound: TireCompoundId,
	out: ResolvedSurfaceGrip
)
	local surf = SURFACES[surfaceName] or DEFAULT_SURFACE
	local comp = COMPOUNDS[compound] or DEFAULT_COMPOUND
	local w = math.clamp(wetness, 0, 1)

	local baseSurfGrip = surf.dryGripScale + (surf.wetGripScale - surf.dryGripScale) * w
	local wetPenalty = 1 - (1 - comp.wetRetention) * w
	local offRoadFactor = math.max(0.45, 1 + comp.offRoadBonus * surf.offRoadBias)

	out.gripScale = math.max(0.08, baseSurfGrip * comp.gripScale * wetPenalty * offRoadFactor)
	out.stiffnessScale = math.max(0.20, surf.stiffnessScale * comp.stiffnessScale * (1 - 0.18 * w))
	out.rollingScale = math.max(0.50, surf.rollingScale * (1 + 0.15 * w))
end

function SurfaceMap.resolve(
	surfaceName: string,
	wetness: number,
	compound: TireCompoundId
): ResolvedSurfaceGrip
	local out: ResolvedSurfaceGrip = {
		gripScale = 1,
		stiffnessScale = 1,
		rollingScale = 1,
	}
	SurfaceMap.resolveInto(surfaceName, wetness, compound, out)
	return out
end

return table.freeze(SurfaceMap)
