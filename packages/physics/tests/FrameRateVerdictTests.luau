--!strict
-- DriveBench frame-rate rules (apps/demo-place/src/server/FrameRateVerdict.luau, spec
-- wheel-contact-edge-force.md §5.4).

local FrameRateVerdict = require("../../../apps/demo-place/src/server/FrameRateVerdict")

local FrameRateVerdictTests = {}

-- A synthetic (simulated, not measured) 3 s window at `wallHz` wall and `simHz` simulation cadence.
local function window(wallHz: number, simHz: number, floorSec: number?): FrameRateVerdict.Window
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
			frameFloorSec = floorSec or 0,
		},
		serverHeartbeats = 180,
		serverWindowSec = 3,
		serverRealPhysicsFps = 60,
	}
end

-- The four windows of a synthetic host whose unfloored cadence is `hostHz`.
local function probe(hostHz: number): { [string]: FrameRateVerdict.Window }
	local windows = {}
	for _, spec in FrameRateVerdict.WINDOWS do
		local hz = if spec.floorSec > 0 then math.min(hostHz, 1 / spec.floorSec) else hostHz
		windows[spec.role] = window(hz, hz, spec.floorSec)
	end
	return windows
end

function FrameRateVerdictTests.register(Harness: any)
	Harness.test("FrameRateVerdict: synthetic stable 240 FPS host reaches every rate", function()
		local result = FrameRateVerdict.qualify(probe(240))
		Harness.assertTrue(result.measured, "all windows measured")
		Harness.assertEqual(result.status, "rates-reached", "all rates")
		Harness.assertEqual(#result.missing, 0, "nothing missing")
	end)

	Harness.test("FrameRateVerdict: 240 FPS is informational, 120 FPS is required", function()
		-- The qualification host (Amendment 2): natural cadence about 150-200 Hz.
		local host = FrameRateVerdict.qualify(probe(190))
		Harness.assertEqual(host.status, "rates-reached", "synthetic 190 FPS host")
		Harness.assertTrue(not host.reached["240"], "240 reported as not reached")
		Harness.assertEqual(#host.missing, 0, "240 never missing")

		local capped = FrameRateVerdict.qualify(probe(60))
		Harness.assertEqual(capped.status, "unsupported-rate", "synthetic 60 FPS host")
		Harness.assertEqual(#capped.missing, 1, "only 120 missing")
		Harness.assertEqual(capped.missing[1], 120, "missing rate")
		Harness.assertEqual(FrameRateVerdict.floorFor(120), 1 / 120, "120 floor")
		Harness.assertEqual(FrameRateVerdict.floorFor(20), 0.05, "20 floor")
		Harness.assertEqual(FrameRateVerdict.floorFor(240), nil, "240 has no floor")
	end)

	Harness.test("FrameRateVerdict: each target needs its own window", function()
		local capped = FrameRateVerdict.qualify(probe(60))
		Harness.assertEqual(capped.status, "unsupported-rate", "synthetic 60 FPS host")

		-- A rate seen in another window, recovery included, does not count.
		local windows = probe(240)
		windows.floor60 = window(240, 240, 1 / 60)
		windows.recovery = window(60, 60)
		local result = FrameRateVerdict.qualify(windows)
		Harness.assertTrue(result.measured, "still measured")
		Harness.assertEqual(result.missing[1], 60, "60 not reached in its window")

		local slowRecovery = probe(240)
		slowRecovery.recovery = window(100, 100)
		Harness.assertEqual(
			FrameRateVerdict.qualify(slowRecovery).status,
			"rates-reached",
			"recovery has no target"
		)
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
		end

		for _, spec in FrameRateVerdict.WINDOWS do
			local absent = probe(240)
			absent[spec.role] = nil
			local result = FrameRateVerdict.qualify(absent)
			Harness.assertEqual(result.status, "invalid-measurement", "no " .. spec.role)

			for label, bad in
				{ empty = empty, stalled = stalled, noClient = noClient, noServer = noServer }
			do
				local partial = probe(240)
				partial[spec.role] = bad
				Harness.assertEqual(
					FrameRateVerdict.qualify(partial).status,
					"invalid-measurement",
					label .. " " .. spec.role
				)
			end
		end

		local wrongFloor = probe(240)
		wrongFloor.floor60 = window(60, 60, 0)
		local result = FrameRateVerdict.qualify(wrongFloor)
		Harness.assertEqual(result.status, "invalid-measurement", "floor not applied")
		Harness.assertEqual(
			FrameRateVerdict.qualify({}).status,
			"invalid-measurement",
			"no windows"
		)
	end)
end

return table.freeze(FrameRateVerdictTests)
