--!strict
-- Multi-FPS obstacle verdict (apps/demo-place/src/server/MultiFpsVerdict.luau, spec
-- wheel-contact-edge-force.md §5.4). Synthetic traces only: they check the verdict logic and are
-- not evidence about any host or vehicle.

local MultiFpsVerdict = require("../../../apps/demo-place/src/server/MultiFpsVerdict")

type Sample = MultiFpsVerdict.Sample
type Run = MultiFpsVerdict.Run

local MultiFpsVerdictTests = {}

local SPEED_MS = 1.6 -- 5.76 km/h
local ON_M, OFF_M = 2.3, 5.3 -- front corners Supported on the plateau between these distances

-- A coast sampled at `rateHz` from R (1 m before G) for 6 s; `shiftM` delays the onset.
local function trace(rateHz: number, shiftM: number?): { Sample }
	local samples: { Sample } = {}
	local dt = 1 / rateHz
	for k = 0, math.floor(6 * rateHz) do
		local x = -1 + SPEED_MS * k * dt
		local on = x >= ON_M + (shiftM or 0) and x < OFF_M
		table.insert(samples, {
			x = x,
			v = SPEED_MS * 3.6,
			dt = dt,
			t = k * dt,
			fl = on,
			fr = on,
			flFz = if on then 3000 else 2500,
			frFz = if on then 3000 else 2500,
		})
	end
	return samples
end

local function run(rateHz: number, samples: { Sample }?): Run
	return {
		rateHz = rateHz,
		trace = { samples = samples or trace(rateHz), wSusLongJ = 0, broken = false },
		own = {
			entryValid = true,
			measured = true,
			rateReached = true,
			nanDetected = false,
			maxHeightGainM = 0.2,
			maxVerticalVelMs = 0.5,
			maxGroundPenetrationM = 0.05,
			minUpY = 0.99,
			driveImpulseNms = 0,
			peakAbsKmh = SPEED_MS * 3.6,
			gateKmh = SPEED_MS * 3.6,
		},
	}
end

local function judge(r60: Run?, r20: Run?, ref: Run?): MultiFpsVerdict.Result
	return MultiFpsVerdict.judge({ ref or run(60), r60 or run(60), r20 or run(20) })
end

local function samplesOf(r: Run): { Sample }
	return (r.trace :: MultiFpsVerdict.Trace).samples
end

function MultiFpsVerdictTests.register(Harness: any)
	Harness.test(
		"MultiFpsVerdict: identical traces pass; 20 FPS positions are only noted",
		function()
			Harness.assertTrue(MultiFpsVerdict.judge({ run(60), run(20) }).passed, "passed")
			local result = judge()
			for _, r in result.runs do
				Harness.assertEqual(r.verdict, "pass", tostring(r.rateHz))
			end
			Harness.assertTrue(#result.runs[3].notes > 0, "20 FPS unresolved positions reported")
			Harness.assertEqual(#result.runs[2].notes, 0, "60 FPS is decidable")
		end
	)

	Harness.test(
		"MultiFpsVerdict: proven position offsets are behaviour at 60 and 20 FPS",
		function()
			Harness.assertEqual(
				judge(run(60, trace(60, 0.10))).runs[2].verdict,
				"behaviour",
				"60 FPS"
			)
			Harness.assertEqual(
				judge(nil, run(20, trace(20, 0.20))).runs[3].verdict,
				"behaviour",
				"20 FPS"
			)
		end
	)

	Harness.test("MultiFpsVerdict: exit speed is shifted to the entry, then limited", function()
		local faster = run(60)
		for _, s in samplesOf(faster) do
			s.v += 0.6 -- a different entry speed, same loss
		end
		Harness.assertEqual(judge(faster).runs[2].verdict, "pass", "entry difference shifted out")

		local gain = run(60)
		for _, s in samplesOf(gain) do
			if s.x > OFF_M then
				s.v += 0.6 -- speed gained after the plateau
			end
		end
		Harness.assertEqual(judge(gain).runs[2].verdict, "behaviour", "0.6 km/h at exit")

		local short = run(60)
		local kept = {}
		for _, s in samplesOf(short) do
			if s.x < 6.0 then
				table.insert(kept, s)
			end
		end
		short = run(60, kept)
		Harness.assertEqual(judge(short).runs[2].verdict, "inconclusive", "exit not reached")
	end)

	Harness.test("MultiFpsVerdict: a negative shifted square gives a defined verdict", function()
		-- Reference 7 -> 4 km/h between G and the exit, run entering at 5: 25 + 16 - 49 < 0.
		local ref = run(60)
		for _, s in samplesOf(ref) do
			s.v = 7 - 3 * math.clamp(s.x / 7, 0, 1)
		end
		local slow = run(60)
		for _, s in samplesOf(slow) do
			s.v = 5
		end
		local r = judge(slow, nil, ref).runs[2]
		Harness.assertEqual(r.verdict, "behaviour", "clamped to 0, then 5 km/h over")
		for _, msg in r.reasons do
			Harness.assertTrue(not string.find(msg, "nan"), "no NaN: " .. msg)
		end
	end)

	Harness.test("MultiFpsVerdict: backward brackets are never judged as positions", function()
		local function backward(r: Run): Run
			local samples = samplesOf(r)
			for k = 1, #samples - 1 do
				if not samples[k].fl and samples[k + 1].fl then
					samples[k + 1].x = samples[k].x - 0.01 -- rolled back across the onset
					break
				end
			end
			return r
		end
		Harness.assertEqual(judge(backward(run(60))).runs[2].verdict, "inconclusive", "60 FPS")
		local coarse = judge(nil, backward(run(20))).runs[3]
		Harness.assertEqual(coarse.verdict, "inconclusive", "20 FPS")
		for _, note in coarse.notes do
			Harness.assertTrue(string.find(note, " fl ") == nil, "all FL brackets must be forward")
		end
		local result = judge(nil, nil, backward(run(60)))
		Harness.assertEqual(result.runs[1].verdict, "behaviour", "incomplete reference")
		Harness.assertEqual(result.runs[2].verdict, "invalid-reference", "60 FPS")
	end)

	Harness.test("MultiFpsVerdict: segment count, open segments and durations", function()
		local split = run(60)
		for _, s in samplesOf(split) do
			if s.x > 3.5 and s.x < 3.7 then
				s.fl = false
			end
		end
		Harness.assertEqual(judge(split).runs[2].verdict, "inconclusive", "extra segment")

		local open = run(20)
		for _, s in samplesOf(open) do
			s.fl = s.fl or s.x >= 6
		end
		Harness.assertEqual(judge(nil, open).runs[3].verdict, "inconclusive", "open at 20 FPS")
		local segments = MultiFpsVerdict.segments(samplesOf(open), "fl")
		Harness.assertEqual(#segments.closed, 1, "closed segment retained")
		Harness.assertTrue(segments.finalOnset ~= nil, "open onset reported")

		local slow = run(60)
		for _, s in samplesOf(slow) do
			s.t *= 1.1 -- durations about 10 % longer, positions unchanged
		end
		Harness.assertEqual(judge(slow).runs[2].verdict, "inconclusive", "unresolved duration")

		-- A one-sample segment gives a zero lower duration bound in the reference.
		local function blip(r: Run): Run
			for _, s in samplesOf(r) do
				if s.x >= 1.0 then
					s.fl = true
					break
				end
			end
			return r
		end
		local zero = judge(blip(run(60)), nil, blip(run(60)))
		Harness.assertEqual(zero.runs[1].verdict, "pass", "reference still usable")
		Harness.assertEqual(zero.runs[2].verdict, "inconclusive", "zero reference duration")
	end)

	Harness.test("MultiFpsVerdict: common distance and vertical velocity", function()
		local result = judge()
		Harness.assertTrue(result.runs[2].commonM ~= nil, "common distance reported")
		local badRef = run(60)
		badRef.own.entryValid = false
		Harness.assertTrue(
			judge(nil, nil, badRef).runs[2].commonM ~= nil,
			"reported with an invalid reference too"
		)
		local broken = run(60)
		local brokenTrace = broken.trace :: MultiFpsVerdict.Trace
		brokenTrace.broken = true
		Harness.assertEqual(
			judge(broken).runs[2].commonM,
			nil,
			"unavailable without a usable trace"
		)

		local empty = judge(run(60, {})).runs[2]
		Harness.assertEqual(empty.verdict, "invalid-measurement", "empty trace")
		Harness.assertEqual(empty.comparison, "not-compared", "nothing compared")
		local both = run(60, {})
		both.own.entryValid = false
		local b = judge(both).runs[2]
		Harness.assertEqual(b.verdict, "invalid-entry", "entry first")
		Harness.assertEqual(b.comparison, "not-compared", "still not compared")

		local unsupported = run(60)
		for _, s in samplesOf(unsupported) do
			s.fl = false
		end
		local u = judge(unsupported).runs[2]
		Harness.assertEqual(u.verdict, "behaviour", "own check fails")
		Harness.assertEqual(u.comparison, "inconclusive", "no peak to compare")

		local jump = run(60)
		jump.own.maxVerticalVelMs = 4.6
		Harness.assertEqual(judge(jump).runs[2].verdict, "behaviour", "vertical velocity")
		local sunk = run(60)
		sunk.own.maxGroundPenetrationM = 0.19
		Harness.assertEqual(judge(sunk).runs[2].verdict, "behaviour", "ground penetration")
	end)

	Harness.test("MultiFpsVerdict: reference and own verdicts", function()
		local badRef = run(60)
		badRef.own.entryValid = false
		local result = judge(nil, nil, badRef)
		Harness.assertEqual(result.runs[1].verdict, "invalid-entry", "reference")
		Harness.assertEqual(result.runs[2].verdict, "invalid-reference", "60 FPS")
		Harness.assertEqual(result.runs[3].verdict, "invalid-reference", "20 FPS")

		local incomplete = run(60)
		for _, s in samplesOf(incomplete) do
			s.fr = s.x >= ON_M
		end
		local r2 = judge(nil, nil, incomplete)
		Harness.assertEqual(r2.runs[1].verdict, "behaviour", "incomplete reference")
		Harness.assertEqual(r2.runs[2].verdict, "invalid-reference", "60 FPS")

		local hot = run(60)
		local hotTrace = hot.trace :: MultiFpsVerdict.Trace
		hotTrace.wSusLongJ = 51
		local r3 = judge(hot, nil, badRef)
		Harness.assertEqual(r3.runs[2].verdict, "behaviour", "own failure kept")
		Harness.assertEqual(r3.runs[2].comparison, "invalid-reference", "comparison")

		local broken = run(60)
		local brokenTrace = broken.trace :: MultiFpsVerdict.Trace
		brokenTrace.broken = true
		Harness.assertEqual(judge(broken).runs[2].verdict, "invalid-measurement", "broken trace")

		local slow = run(20)
		slow.own.rateReached = false
		Harness.assertEqual(judge(nil, slow).runs[3].verdict, "unsupported-rate", "rate")
	end)

	Harness.test("MultiFpsVerdict: bracket outcomes follow the ±0.05 m interval rule", function()
		Harness.assertEqual(MultiFpsVerdict.offsetOutcome(2.30, 2.32, 2.30, 2.31), "pass", "inside")
		Harness.assertEqual(
			MultiFpsVerdict.offsetOutcome(2.40, 2.42, 2.30, 2.31),
			"behaviour",
			"outside"
		)
		Harness.assertEqual(
			MultiFpsVerdict.offsetOutcome(2.28, 2.36, 2.29, 2.31),
			"inconclusive",
			"wide"
		)
	end)
end

return table.freeze(MultiFpsVerdictTests)
