--!strict
--!native
--!optimize 2

-- Pure SI <-> Roblox unit conversion helpers.
-- Roblox standard metric scale: 1 stud = 0.28 m, 1 RMU (Roblox Mass Unit) = 21.952 kg.

local Units = {}

Units.METERS_PER_STUD = 0.28
Units.STUDS_PER_METER = 1 / Units.METERS_PER_STUD
Units.KG_PER_RMU = 21.952
Units.RMU_PER_KG = 1 / Units.KG_PER_RMU
Units.GRAVITY_EARTH_MS2 = 9.80665
Units.LBFT_TO_NM = 1.356
Units.KMH_PER_MS = 3.6
Units.MS_PER_KMH = 1 / Units.KMH_PER_MS
Units.TWO_PI = math.pi * 2

Units.FORCE_N_TO_ROBLOX = Units.RMU_PER_KG * Units.STUDS_PER_METER
Units.STIFFNESS_NM_TO_ROBLOX = Units.RMU_PER_KG
Units.DAMPING_NSM_TO_ROBLOX = Units.RMU_PER_KG
Units.TORQUE_NM_TO_ROBLOX = Units.FORCE_N_TO_ROBLOX * Units.STUDS_PER_METER

function Units.metersToStuds(meters: number): number
	return meters * Units.STUDS_PER_METER
end

function Units.studsToMeters(studs: number): number
	return studs * Units.METERS_PER_STUD
end

function Units.kmhToMs(kmh: number): number
	return kmh * Units.MS_PER_KMH
end

function Units.msToKmh(ms: number): number
	return ms * Units.KMH_PER_MS
end

function Units.rpmToRadPerSec(rpm: number): number
	return (rpm * Units.TWO_PI) / 60
end

function Units.radPerSecToRpm(radPerSec: number): number
	return (radPerSec * 60) / Units.TWO_PI
end

function Units.kgToRmu(kg: number): number
	return kg * Units.RMU_PER_KG
end

function Units.rmuToKg(rmu: number): number
	return rmu * Units.KG_PER_RMU
end

function Units.newtonsToRobloxForce(newtons: number): number
	return newtons * Units.FORCE_N_TO_ROBLOX
end

function Units.nmToRobloxTorque(newtonMeters: number): number
	return newtonMeters * Units.TORQUE_NM_TO_ROBLOX
end

function Units.kgfMmToRobloxStiffness(kgfPerMm: number): number
	return kgfPerMm * 9806.65 * Units.STIFFNESS_NM_TO_ROBLOX
end

function Units.thousandsKgSToRobloxDamping(thousandsKgPerSec: number): number
	return thousandsKgPerSec * 1000 * Units.DAMPING_NSM_TO_ROBLOX
end

return table.freeze(Units)
