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

export type Role = "natural" | "floor120" | "floor60" | "floor20" | "recovery"

export type WindowSpec = {
	role: Role,
	floorSec: number,
	targetHz: number?, -- `nil`: the window only has to be a valid measurement
	required: boolean, -- false: the target is reported but never required (Amendment 2)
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
local FLOOR_EPSILON_SEC = 1e-9

local FrameRateVerdict = {}

-- Required rates (§5.4 Amendment 2: 120 FPS is the measured reference); 240 is informational.
FrameRateVerdict.TARGETS = table.freeze({ 20, 60, 120 })
FrameRateVerdict.INFORMATIONAL = table.freeze({ 240 })

-- The probe's windows, in run order. Each target is judged only in its own window.
FrameRateVerdict.WINDOWS = table.freeze({
	table.freeze(
		{ role = "natural", floorSec = 0, targetHz = 240, required = false } :: WindowSpec
	),
	table.freeze(
		{ role = "floor120", floorSec = 1 / 120, targetHz = 120, required = true } :: WindowSpec
	),
	table.freeze(
		{ role = "floor60", floorSec = 1 / 60, targetHz = 60, required = true } :: WindowSpec
	),
	table.freeze(
		{ role = "floor20", floorSec = 0.05, targetHz = 20, required = true } :: WindowSpec
	),
	table.freeze({ role = "recovery", floorSec = 0, required = false } :: WindowSpec),
})

-- The `PreRender` floor (s) that produces `targetHz` (Amendment 2 run protocol).
function FrameRateVerdict.floorFor(targetHz: number): number?
	for _, spec in FrameRateVerdict.WINDOWS do
		if spec.targetHz == targetHz and spec.floorSec > 0 then
			return spec.floorSec
		end
	end
	return nil
end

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

-- A window counts for its role only if the client also applied that role's floor.
local function isValidFor(window: Window, spec: WindowSpec): boolean
	local stats = window.client
	return stats ~= nil
		and math.abs(stats.frameFloorSec - spec.floorSec) <= FLOOR_EPSILON_SEC
		and FrameRateVerdict.isValid(window)
end

-- All windows must be present and valid, and each target must be reached in its own window.
function FrameRateVerdict.qualify(windows: { [string]: Window }): Qualification
	local measured = true
	local reached: { [string]: boolean } = {}
	for _, spec in FrameRateVerdict.WINDOWS do
		local window = windows[spec.role]
		local valid = window ~= nil and isValidFor(window, spec)
		measured = measured and valid
		local target = spec.targetHz
		if target ~= nil then
			reached[tostring(target)] = window ~= nil
				and valid
				and FrameRateVerdict.reaches(window, target)
		end
	end
	local missing: { number } = {}
	for _, target in FrameRateVerdict.TARGETS do
		if not reached[tostring(target)] then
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
