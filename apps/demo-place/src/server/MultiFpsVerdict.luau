--!strict
-- DriveBench-only verdict for `ObstacleStepCoastMultiFps` (docs/specs/wheel-contact-edge-force.md
-- §5.4). Pure, so Lune tests it. Every run gets an own verdict; the 60 and 20 FPS runs also get a
-- comparison verdict against the measured 120 FPS reference. Contact state is sampled once per
-- runtime step, so a transition is only known to lie between two samples (a bracket) and is never
-- interpolated. Limits are the spec's and are not tuned here.

local TraceBrackets = require("./TraceBrackets")

export type Sample = TraceBrackets.Sample
export type Segment = TraceBrackets.Segment
export type Segments = TraceBrackets.Segments

export type Trace = {
	samples: { Sample },
	wSusLongJ: number,
	broken: boolean,
	brokenReason: string?,
}

-- Checks measured outside the trace (server).
export type Own = {
	entryValid: boolean,
	measured: boolean,
	rateReached: boolean,
	nanDetected: boolean,
	maxHeightGainM: number,
	maxVerticalVelMs: number,
	maxGroundPenetrationM: number,
	minUpY: number,
	driveImpulseNms: number,
	peakAbsKmh: number,
	gateKmh: number,
}

export type Run = { rateHz: number, own: Own, trace: Trace? }
export type Outcome = TraceBrackets.Outcome

export type RunResult = {
	rateHz: number,
	verdict: string,
	ownVerdict: string,
	comparison: string?, -- nil for the reference
	reasons: { string },
	notes: { string }, -- unresolved 20 FPS positions: reported, not failing
	commonM: number?, -- smaller of the two trace maxima; nil (unavailable) without usable traces
}

export type Result = { passed: boolean, runs: { RunResult } }

local L = table.freeze({
	exitM = 7.0,
	exitKmh = 0.5,
	peakFzRatio = 0.10,
	positionM = 0.05,
	timeRatio = 0.10,
	wSusLongJ = 50,
	driveNms = 1,
	heightGainM = 0.85,
	verticalVelMs = 4.5,
	penetrationM = 0.18,
	minUpY = 0.90,
	overGateKmh = 0.5,
	minSupported = 3,
	undecidablePositionHz = 20,
})

local MultiFpsVerdict = {}
MultiFpsVerdict.LIMITS = L
MultiFpsVerdict.REFERENCE_HZ = 120
MultiFpsVerdict.RATES = table.freeze({ 120, 60, 20 })

MultiFpsVerdict.speedAt = TraceBrackets.speedAt
MultiFpsVerdict.maxX = TraceBrackets.maxX
MultiFpsVerdict.segments = TraceBrackets.segments
MultiFpsVerdict.peakFz = TraceBrackets.peakFz
MultiFpsVerdict.offsetOutcome = TraceBrackets.offsetOutcome
MultiFpsVerdict.timeOutcome = TraceBrackets.timeOutcome

local peakFz, supportedCount = TraceBrackets.peakFz, TraceBrackets.supportedCount
local CORNERS = table.freeze({ "fl", "fr" })

-- Own checks ("Own checks, every run"; for the reference also "Usable reference").
function MultiFpsVerdict.ownReasons(run: Run, isReference: boolean): { string }
	local o, reasons = run.own, {}
	local function check(ok: boolean, msg: string)
		if not ok then
			table.insert(reasons, msg)
		end
	end
	local samples = if run.trace ~= nil then run.trace.samples else {}
	for _, key in CORNERS do
		check(supportedCount(samples, key) >= L.minSupported, key .. " not Supported on obstacle")
		if isReference then
			local segs = MultiFpsVerdict.segments(samples, key)
			local forward = true
			for _, seg in segs.closed do
				forward = forward and seg.onA < seg.onB and seg.offA < seg.offB
			end
			check(
				#segs.closed > 0 and forward and not segs.open,
				"incomplete-reference: " .. key .. " brackets"
			)
		end
	end
	if isReference then
		check(
			MultiFpsVerdict.speedAt(samples, 0) ~= nil
				and MultiFpsVerdict.speedAt(samples, L.exitM) ~= nil,
			"incomplete-reference: crossings of 0 and exit"
		)
	end
	local w = if run.trace ~= nil then run.trace.wSusLongJ else 0
	check(w <= L.wSusLongJ, string.format("Wsus,long=%.1fJ", w))
	check(not o.nanDetected, "NaN")
	check(o.maxHeightGainM <= L.heightGainM, string.format("heightGain=%.2fm", o.maxHeightGainM))
	check(
		o.maxVerticalVelMs <= L.verticalVelMs,
		string.format("verticalVel=%.2fm/s", o.maxVerticalVelMs)
	)
	check(
		o.maxGroundPenetrationM <= L.penetrationM,
		string.format("penetration=%.3fm", o.maxGroundPenetrationM)
	)
	check(o.minUpY > L.minUpY, string.format("minUpY=%.3f", o.minUpY))
	check(o.driveImpulseNms <= L.driveNms, string.format("drive=%.2fN*m*s", o.driveImpulseNms))
	check(o.peakAbsKmh <= o.gateKmh + L.overGateKmh, string.format("peak=%.2fkm/h", o.peakAbsKmh))
	return reasons
end

function MultiFpsVerdict.ownVerdict(run: Run, isReference: boolean): (string, { string })
	local tr = run.trace
	if not run.own.entryValid then
		return "invalid-entry", {}
	elseif not run.own.measured or tr == nil or tr.broken or #tr.samples == 0 then
		local why = if tr ~= nil and tr.broken
			then tr.brokenReason or "broken trace"
			else "window or trace"
		return "invalid-measurement", { why }
	elseif not run.own.rateReached then
		return "unsupported-rate", {}
	end
	local reasons = MultiFpsVerdict.ownReasons(run, isReference)
	return if #reasons > 0 then "behaviour" else "pass", reasons
end

local function usable(tr: Trace?): boolean
	return tr ~= nil and not tr.broken and #tr.samples > 0
end

-- Comparison with a usable reference: (behaviour reasons, inconclusive reasons, notes). Each
-- check is judged alone; `judge` combines them (behaviour first).
function MultiFpsVerdict.compare(run: Run, ref: Run): ({ string }, { string }, { string })
	local bad, unsure, notes = {}, {}, {}
	local s, r = (run.trace :: Trace).samples, (ref.trace :: Trace).samples
	local v, vr = MultiFpsVerdict.speedAt(s, L.exitM), MultiFpsVerdict.speedAt(r, L.exitM)
	local v0, vr0 = MultiFpsVerdict.speedAt(s, 0), MultiFpsVerdict.speedAt(r, 0)
	if v == nil or vr == nil or v0 == nil or vr0 == nil then
		table.insert(unsure, "crossing of 0 or exit missing")
	else
		local pred = math.sqrt(math.max(v0 ^ 2 + vr ^ 2 - vr0 ^ 2, 0))
		if math.abs(v - pred) > L.exitKmh then
			table.insert(bad, string.format("exit %.2f vs predicted %.2fkm/h", v, pred))
		end
	end
	local undecidable = run.rateHz <= L.undecidablePositionHz
	for _, key in CORNERS do
		local p, pr = peakFz(s, key), peakFz(r, key)
		if supportedCount(s, key) == 0 then
			table.insert(unsure, key .. " peakFz: no Supported sample")
		elseif math.abs(p - pr) > L.peakFzRatio * pr then
			table.insert(bad, string.format("%s peakFz %.0f vs %.0fN", key, p, pr))
		end
		local segments = MultiFpsVerdict.segments(s, key)
		local segs = segments.closed
		local refSegs = MultiFpsVerdict.segments(r, key).closed
		if segments.open then
			table.insert(unsure, key .. " segment open")
		elseif #segs ~= #refSegs then
			table.insert(unsure, string.format("%s segments %d vs %d", key, #segs, #refSegs))
		else
			local durationsPass = true
			local allForward = true
			for i, seg in segs do
				local rs = refSegs[i]
				local out = MultiFpsVerdict.timeOutcome(seg, rs)
				durationsPass = durationsPass and out == "pass"
				allForward = allForward and seg.onA < seg.onB and seg.offA < seg.offB
				local msg = string.format(
					"%s time%d [%.3f,%.3f]s vs [%.3f,%.3f]s",
					key,
					i,
					seg.minS,
					seg.maxS,
					rs.minS,
					rs.maxS
				)
				if out == "behaviour" then
					table.insert(bad, msg)
				elseif out == "inconclusive" then
					table.insert(unsure, msg)
				end
			end
			for i, seg in segs do
				local rs = refSegs[i]
				local edges = {
					{ name = "onset", a = seg.onA, b = seg.onB, ar = rs.onA, br = rs.onB },
					{ name = "loss", a = seg.offA, b = seg.offB, ar = rs.offA, br = rs.offB },
				}
				for _, e in edges do
					local msg = string.format(
						"%s %s%d [%.3f,%.3f] vs [%.3f,%.3f]m",
						key,
						e.name,
						i,
						e.a,
						e.b,
						e.ar,
						e.br
					)
					-- Positions are judged only on forward brackets; a backward one is never excused.
					local out: Outcome = if e.a < e.b
						then MultiFpsVerdict.offsetOutcome(e.a, e.b, e.ar, e.br)
						else "inconclusive"
					if out == "behaviour" then
						table.insert(bad, msg)
					elseif e.a >= e.b then
						table.insert(unsure, "backward bracket " .. msg)
					elseif out == "inconclusive" then
						if undecidable and durationsPass and allForward then
							table.insert(notes, "unresolved-position " .. msg)
						else
							table.insert(unsure, "inconclusive position " .. msg)
						end
					end
				end
			end
		end
	end
	return bad, unsure, notes
end

-- `runs[1]` is the reference. Every run is judged and reported, failed or not.
function MultiFpsVerdict.judge(runs: { Run }): Result
	local results: { RunResult } = {}
	local ref = runs[1]
	local refOwn = if ref ~= nil then (MultiFpsVerdict.ownVerdict(ref, true)) else "missing"
	for i, run in runs do
		local own, reasons = MultiFpsVerdict.ownVerdict(run, i == 1)
		local res: RunResult = {
			rateHz = run.rateHz,
			verdict = own,
			ownVerdict = own,
			comparison = nil,
			reasons = reasons,
			notes = {},
			commonM = nil,
		}
		if i > 1 then
			local tr, refTr = run.trace, ref.trace
			if usable(tr) and usable(refTr) then
				res.commonM = math.min(
					MultiFpsVerdict.maxX((tr :: Trace).samples),
					MultiFpsVerdict.maxX((refTr :: Trace).samples)
				)
			end
			local comparison = if refOwn ~= "pass" then "invalid-reference" else "not-compared"
			if refOwn == "pass" and usable(tr) then
				local bad, unsure, notes = MultiFpsVerdict.compare(run, ref)
				res.notes = notes
				comparison = if #bad > 0
					then "behaviour"
					elseif #unsure > 0 then "inconclusive"
					else "pass"
				for _, list in { bad, unsure } do
					for _, msg in list do
						table.insert(res.reasons, msg)
					end
				end
			end
			res.comparison = comparison
			if own == "pass" then
				res.verdict = comparison
			end
		end
		table.insert(results, res)
	end
	local passed = #results == #MultiFpsVerdict.RATES
	for _, r in results do
		passed = passed and r.verdict == "pass"
	end
	return { passed = passed, runs = results }
end

return table.freeze(MultiFpsVerdict)
