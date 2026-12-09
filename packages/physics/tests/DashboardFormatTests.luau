--!strict

local DashboardFormat = require("../../plugins/telemetry-dashboard/src/DashboardFormat")
local Units = require("../src/Units")

local DashboardFormatTests = {}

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
end

return table.freeze(DashboardFormatTests)
