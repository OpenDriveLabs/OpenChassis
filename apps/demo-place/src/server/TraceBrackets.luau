--!strict
-- Contact-trace brackets for `ObstacleStepCoastMultiFps` (docs/specs/wheel-contact-edge-force.md
-- §5.4, "Transition brackets"). Pure. Contact state is sampled once per runtime step, so a
-- transition is only known to lie between two samples and is never interpolated.

export type Sample = {
	x: number, -- front-mount distance past G (m)
	v: number, -- signed lane speed (km/h)
	dt: number, -- raw deltaTimeSim (s)
	t: number, -- elapsed simulation time at the start of the step (s)
	fl: boolean, -- FL Supported on the obstacle
	fr: boolean,
	flFz: number, -- N
	frFz: number,
}

export type Segment = {
	onA: number, -- onset bracket [onA, onB] (m)
	onB: number,
	offA: number, -- loss bracket [offA, offB] (m)
	offB: number,
	minS: number, -- time Supported bounds (s)
	maxS: number,
}

export type Outcome = "pass" | "behaviour" | "inconclusive"

export type Bracket = { a: number, b: number }

export type Segments = {
	closed: { Segment },
	open: boolean,
	initialLoss: Bracket?,
	finalOnset: Bracket?,
}

local POSITION_M = 0.05
local TIME_RATIO = 0.10

local TraceBrackets = {}

function TraceBrackets.flag(s: Sample, key: string): boolean
	return if key == "fl" then s.fl else s.fr
end

function TraceBrackets.load(s: Sample, key: string): number
	return if key == "fl" then s.flFz else s.frFz
end

-- Speed (km/h) at the first forward crossing of x, linearly interpolated; nil if never crossed.
function TraceBrackets.speedAt(samples: { Sample }, x: number): number?
	for i = 2, #samples do
		local a, b = samples[i - 1], samples[i]
		if a.x < x and b.x >= x then
			return a.v + (b.v - a.v) * (x - a.x) / (b.x - a.x)
		end
	end
	return nil
end

function TraceBrackets.maxX(samples: { Sample }): number
	local m = -math.huge
	for _, s in samples do
		m = math.max(m, s.x)
	end
	return m
end

-- Preserve closed segments and the measured edge of each open segment.
function TraceBrackets.segments(samples: { Sample }, key: string): Segments
	local flag = TraceBrackets.flag
	local n = #samples
	local out: Segments = {
		closed = {},
		open = n > 0 and (flag(samples[1], key) or flag(samples[n], key)),
	}
	local on: number? = nil
	for k = 1, n - 1 do
		local a, b = flag(samples[k], key), flag(samples[k + 1], key)
		if not a and b then
			on = k
		elseif a and not b then
			local o = on
			if o == nil then
				out.initialLoss = { a = samples[k].x, b = samples[k + 1].x }
			else
				table.insert(out.closed, {
					onA = samples[o].x,
					onB = samples[o + 1].x,
					offA = samples[k].x,
					offB = samples[k + 1].x,
					minS = samples[k].t - samples[o + 1].t,
					maxS = samples[k + 1].t - samples[o].t,
				})
			end
			on = nil
		end
	end
	if on ~= nil then
		out.finalOnset = { a = samples[on].x, b = samples[on + 1].x }
	end
	return out
end

-- Offset of a bracket [a, b] from the reference's [aRef, bRef], judged against ±0.05 m.
function TraceBrackets.offsetOutcome(a: number, b: number, aRef: number, bRef: number): Outcome
	local lo, hi = a - bRef, b - aRef
	if lo >= -POSITION_M and hi <= POSITION_M then
		return "pass"
	elseif hi < -POSITION_M or lo > POSITION_M then
		return "behaviour"
	end
	return "inconclusive"
end

-- Run/reference ratio of the time Supported, judged against 0.90-1.10.
function TraceBrackets.timeOutcome(seg: Segment, ref: Segment): Outcome
	if ref.minS <= 0 or ref.maxS <= 0 then
		return "inconclusive"
	end
	local lo, hi = seg.minS / ref.maxS, seg.maxS / ref.minS
	if lo >= 1 - TIME_RATIO and hi <= 1 + TIME_RATIO then
		return "pass"
	elseif hi < 1 - TIME_RATIO or lo > 1 + TIME_RATIO then
		return "behaviour"
	end
	return "inconclusive"
end

function TraceBrackets.peakFz(samples: { Sample }, key: string): number
	local peak = 0
	for _, s in samples do
		if TraceBrackets.flag(s, key) then
			peak = math.max(peak, TraceBrackets.load(s, key))
		end
	end
	return peak
end

function TraceBrackets.supportedCount(samples: { Sample }, key: string): number
	local n = 0
	for _, s in samples do
		if TraceBrackets.flag(s, key) then
			n += 1
		end
	end
	return n
end

return table.freeze(TraceBrackets)
