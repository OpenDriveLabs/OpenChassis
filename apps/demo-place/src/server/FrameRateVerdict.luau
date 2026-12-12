--!strict
-- DriveBench-only frame-rate rules (docs/specs/wheel-contact-edge-force.md §5.4). Pure, so Lune
-- tests it: turns client and server window samples into cadences, a validity check and a rate
-- qualification. A valid measurement never implies that a rate qualified.

export type FrameStats = {
	simSamples: number,
	medianDtSim: number,
	p10DtSim: number,
	p90DtSim: number,
	wallIntervals: number,
	wallSpanSec: number,
	medianWallDt: number,
	maxWallDt: number,
	windowSec: number,
	frameFloorSec: number,
}

export type Window = {
	client: FrameStats?,
	serverHeartbeats: number,
	serverWindowSec: number,
	serverRealPhysicsFps: number,
}

export type Cadence = {
	wallMeanHz: number,
	wallMedianHz: number,
	simHz: number,
}

export type Qualification = {
	measured: boolean,
	status: "invalid-measurement" | "unsupported-rate" | "rates-reached",
	reached: { [string]: boolean },
	missing: { number },
}

local TOLERANCE = 0.10
local MIN_WALL_COVERAGE = 0.90

local FrameRateVerdict = {}

FrameRateVerdict.TARGETS = table.freeze({ 20, 60, 240 })

local function ratio(num: number, den: number): number
	return if den > 0 then num / den else 0
end

function FrameRateVerdict.cadence(stats: FrameStats): Cadence
	return {
		wallMeanHz = ratio(stats.wallIntervals, stats.wallSpanSec),
		wallMedianHz = ratio(1, stats.medianWallDt),
		simHz = ratio(1, stats.medianDtSim),
	}
end

function FrameRateVerdict.isValid(window: Window): boolean
	local stats = window.client
	if stats == nil or window.serverHeartbeats < 1 then
		return false
	end
	return stats.simSamples >= 1
		and stats.wallIntervals >= 1
		and stats.medianDtSim > 0
		and stats.medianWallDt > 0
		and stats.windowSec > 0
		and stats.wallSpanSec >= MIN_WALL_COVERAGE * stats.windowSec
end

function FrameRateVerdict.reaches(window: Window, targetHz: number): boolean
	local stats = window.client
	if stats == nil or not FrameRateVerdict.isValid(window) then
		return false
	end
	local c = FrameRateVerdict.cadence(stats)
	for _, hz in { c.wallMeanHz, c.wallMedianHz, c.simHz } do
		if math.abs(hz - targetHz) > TOLERANCE * targetHz then
			return false
		end
	end
	return true
end

-- Every window must be a valid measurement, and every target must be reached by one of them.
function FrameRateVerdict.qualify(windows: { Window }): Qualification
	local measured = #windows > 0
	for _, window in windows do
		measured = measured and FrameRateVerdict.isValid(window)
	end
	local reached: { [string]: boolean } = {}
	local missing: { number } = {}
	for _, target in FrameRateVerdict.TARGETS do
		local ok = false
		for _, window in windows do
			ok = ok or FrameRateVerdict.reaches(window, target)
		end
		reached[tostring(target)] = ok
		if not ok then
			table.insert(missing, target)
		end
	end
	return {
		measured = measured,
		status = if not measured
			then "invalid-measurement"
			elseif #missing > 0 then "unsupported-rate"
			else "rates-reached",
		reached = reached,
		missing = missing,
	}
end

return table.freeze(FrameRateVerdict)
