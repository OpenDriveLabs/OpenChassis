--!strict

local DashboardFormat = require("../../plugins/telemetry-dashboard/src/DashboardFormat")
local RefreshClock = require("../../plugins/telemetry-dashboard/src/RefreshClock")
local Units = require("../src/Units")

local DashboardFormatTests = {}

local UPDATE_INTERVAL_SEC = 0.05

local function countUpdates(fps: number, seconds: number): number
	local clock = RefreshClock.create(UPDATE_INTERVAL_SEC)
	local dt = 1 / fps
	local updates = 0
	for _ = 1, math.round(fps * seconds) do
		if clock.step(dt) then
			updates += 1
		end
	end
	return updates
end

function DashboardFormatTests.register(Harness: any)
	Harness.test("DashboardFormat: speed uses km/h consistent with Units", function()
		Harness.assertNear(DashboardFormat.speedKmh(30), Units.msToKmh(30), 1e-9, "30 m/s")
		Harness.assertEqual(DashboardFormat.speedText(30), "108 km/h", "30 m/s text")
		Harness.assertEqual(DashboardFormat.speedText(0), "0 km/h", "rest text")
		Harness.assertEqual(DashboardFormat.speedText(-30), "108 km/h", "reverse shows magnitude")
		Harness.assertEqual(DashboardFormat.speedText(0 / 0), "0 km/h", "NaN speed")
		Harness.assertEqual(DashboardFormat.speedText(math.huge), "0 km/h", "Inf speed")
	end)

	Harness.test("DashboardFormat: RPM rounding, clamping and guards", function()
		Harness.assertEqual(DashboardFormat.rpmText(3456.4), "3456 RPM", "rounds down")
		Harness.assertEqual(DashboardFormat.rpmText(3456.6), "3457 RPM", "rounds up")
		Harness.assertEqual(DashboardFormat.rpmText(-50), "0 RPM", "negative clamps to 0")
		Harness.assertEqual(DashboardFormat.rpmText(0 / 0), "0 RPM", "NaN rpm")
	end)

	Harness.test("DashboardFormat: gear labels", function()
		Harness.assertEqual(DashboardFormat.gearText(-1), "R", "reverse")
		Harness.assertEqual(DashboardFormat.gearText(0), "N", "neutral")
		Harness.assertEqual(DashboardFormat.gearText(1), "1", "first")
		Harness.assertEqual(DashboardFormat.gearText(6), "6", "sixth")
		Harness.assertEqual(DashboardFormat.gearText(0 / 0), "N", "NaN gear")
	end)

	Harness.test("RefreshClock: 20 Hz cadence at 20 / 60 / 240 FPS (10 s)", function()
		for _, fps in { 20, 60, 240 } do
			local updates = countUpdates(fps, 10)
			-- 10 s at 20 Hz = 200 updates; the first call always updates.
			Harness.assertTrue(
				updates >= 200 and updates <= 201,
				string.format("%d FPS gave %d updates in 10 s (expected 200..201)", fps, updates)
			)
		end
	end)

	Harness.test("RefreshClock: carries the remainder and survives bad or huge dt", function()
		local clock = RefreshClock.create(UPDATE_INTERVAL_SEC)
		Harness.assertTrue(clock.step(0.001), "first step updates immediately")
		Harness.assertTrue(not clock.step(0.03), "below interval does not update")
		Harness.assertTrue(clock.step(0.03), "0.06 s accumulated updates")
		-- 0.01 s of the previous 0.06 s is carried, so 0.04 s more reaches 0.05 s.
		Harness.assertTrue(not clock.step(0.03), "0.04 s carried does not update yet")
		Harness.assertTrue(clock.step(0.01), "carried remainder reaches the interval")
		Harness.assertTrue(not clock.step(0 / 0), "NaN dt is ignored")
		Harness.assertTrue(not clock.step(-1), "negative dt is ignored")
		Harness.assertTrue(clock.step(5), "huge dt updates once")
		Harness.assertTrue(not clock.step(0.01), "huge dt does not queue a burst")
	end)
end

return table.freeze(DashboardFormatTests)
