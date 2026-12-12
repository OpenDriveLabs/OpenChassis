--!strict
-- DriveBench frame-rate rules (apps/demo-place/src/server/FrameRateVerdict.luau, spec
-- wheel-contact-edge-force.md §5.4).

local FrameRateVerdict = require("../../../apps/demo-place/src/server/FrameRateVerdict")

local FrameRateVerdictTests = {}

-- A 3 s window at `wallHz` wall cadence and `simHz` simulation cadence.
local function window(wallHz: number, simHz: number): FrameRateVerdict.Window
	local intervals = math.floor(wallHz * 3) - 1
	return {
		client = {
			simSamples = intervals + 1,
			medianDtSim = 1 / simHz,
			p10DtSim = 1 / simHz,
			p90DtSim = 1 / simHz,
			wallIntervals = intervals,
			wallSpanSec = intervals / wallHz,
			medianWallDt = 1 / wallHz,
			maxWallDt = 1 / wallHz,
			windowSec = 3,
			frameFloorSec = 0,
		},
		serverHeartbeats = 180,
		serverWindowSec = 3,
		serverRealPhysicsFps = 60,
	}
end

function FrameRateVerdictTests.register(Harness: any)
	Harness.test("FrameRateVerdict: 240 FPS is mandatory for qualification", function()
		local without = FrameRateVerdict.qualify({ window(20, 20), window(60, 60) })
		Harness.assertTrue(without.measured, "both windows measured")
		Harness.assertEqual(without.status, "unsupported-rate", "240 missing")
		Harness.assertEqual(without.missing[1], 240, "missing rate")

		local all = FrameRateVerdict.qualify({ window(20, 20), window(60, 60), window(240, 240) })
		Harness.assertEqual(all.status, "rates-reached", "all rates")
	end)

	Harness.test("FrameRateVerdict: simulation cadence alone does not reach a rate", function()
		Harness.assertTrue(not FrameRateVerdict.reaches(window(60, 240), 240), "wall 60")
		Harness.assertTrue(not FrameRateVerdict.reaches(window(240, 60), 240), "sim 60")
		local slow = window(60, 60)
		local stats = slow.client
		if stats ~= nil then
			stats.wallSpanSec = stats.wallIntervals / 50 -- median says 60, elapsed time says 50
			stats.windowSec = stats.wallSpanSec
		end
		Harness.assertTrue(not FrameRateVerdict.reaches(slow, 60), "mean cadence 50")
	end)

	Harness.test("FrameRateVerdict: empty or partial windows are invalid measurements", function()
		local empty = window(60, 60)
		local stats = empty.client
		if stats ~= nil then
			stats.simSamples, stats.wallIntervals = 0, 0
			stats.wallSpanSec, stats.medianWallDt, stats.medianDtSim = 0, 0, 0
		end
		local stalled = window(60, 60)
		local stalledStats = stalled.client
		if stalledStats ~= nil then
			stalledStats.wallSpanSec = 1 -- rendered for 1 s of the 3 s window
			stalledStats.wallIntervals = 60
		end
		local noClient = window(60, 60)
		noClient.client = nil
		local noServer = window(60, 60)
		noServer.serverHeartbeats = 0

		for label, bad in
			{ empty = empty, stalled = stalled, noClient = noClient, noServer = noServer }
		do
			Harness.assertTrue(not FrameRateVerdict.isValid(bad), label)
			local result = FrameRateVerdict.qualify({ window(60, 60), bad })
			Harness.assertEqual(result.status, "invalid-measurement", label)
		end
		Harness.assertEqual(
			FrameRateVerdict.qualify({}).status,
			"invalid-measurement",
			"no windows"
		)
	end)
end

return table.freeze(FrameRateVerdictTests)
