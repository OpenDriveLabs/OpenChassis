--!strict
--!native
--!optimize 2

-- Pure SI <-> Roblox Studs conversion helpers.
-- Roblox standard metric scale: 1 stud = 0.28 meters.

local Units = {}

Units.METERS_PER_STUD = 0.28
Units.STUDS_PER_METER = 1 / Units.METERS_PER_STUD
Units.KMH_PER_MS = 3.6
Units.MS_PER_KMH = 1 / Units.KMH_PER_MS
Units.TWO_PI = math.pi * 2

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

return table.freeze(Units)
