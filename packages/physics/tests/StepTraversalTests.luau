--!strict
-- Step traversal energy and edge-rest checks (spec wheel-contact-edge-force §5.1), with the
-- strut axis and the edge normal as negative controls.

local StepTraversal = require("./StepTraversal")
local Units = require("../src/Units")

local HEIGHTS = { 0.10, 0.20, 0.30 }
local SPEEDS_KMH = { 3, 6, 12 }
local FPS = { 20, 60, 120, 240 }
-- COM start that puts the front wheel centre 0.16 m before the 0.20 m plateau face.
local EDGE_REST_X = 6.0 - 0.16 - 2.7 * 0.56

local function register(Harness: any)
	Harness.test("StepTraversal: coasting over a plateau gains no longitudinal energy", function()
		for _, h in HEIGHTS do
			for _, v in SPEEDS_KMH do
				for _, fps in FPS do
					local r = StepTraversal.run(h, v, 1 / fps, "supportFace")
					local tag = string.format("h=%.2f v=%d fps=%d", h, v, fps)
					Harness.assertTrue(r.finished, tag .. ": crossed and settled")
					Harness.assertTrue(
						r.maxKLong <= r.entryKLong * 1.001,
						string.format(
							"%s: K_long %.2f > entry %.2f J",
							tag,
							r.maxKLong,
							r.entryKLong
						)
					)
					Harness.assertTrue(
						r.wSusLong <= 1e-6,
						string.format("%s: W_sus,long %.3g J", tag, r.wSusLong)
					)
					local gain = r.exitEnergy - r.entryEnergy
					Harness.assertTrue(
						gain <= r.profileWork + 0.005 * r.entryEnergy,
						string.format(
							"%s: dE %.1f J > W_prof %.1f J + 0.5%%",
							tag,
							gain,
							r.profileWork
						)
					)
				end
			end
		end
	end)

	Harness.test("StepTraversal: a car resting against a step edge does not drift", function()
		for _, fps in FPS do
			local r = StepTraversal.run(0.20, 0, 1 / fps, "supportFace", EDGE_REST_X, 3)
			Harness.assertTrue(
				math.abs(r.driftMeters) <= 0.05,
				string.format("drift %.3f m", r.driftMeters)
			)
			Harness.assertTrue(
				Units.msToKmh(r.peakSpeedMs) <= 0.5,
				string.format("peak %.3f m/s", r.peakSpeedMs)
			)
		end
	end)

	Harness.test(
		"StepTraversal: negative controls (strut axis, edge normal) fail the checks",
		function()
			for _, fps in FPS do
				local strut = StepTraversal.run(0.20, 6, 1 / fps, "strut")
				Harness.assertTrue(
					strut.maxKLong > strut.entryKLong * 1.001,
					"strut axis gains K_long through pitch"
				)
				local edge = StepTraversal.run(0.20, 0, 1 / fps, "edgeNormal", EDGE_REST_X, 3)
				Harness.assertTrue(
					math.abs(edge.driftMeters) > 0.05,
					"edge normal pushes a resting car off the edge"
				)
			end
		end
	)
end

return table.freeze({ register = register })
