--!strict
-- Wheel contact weights, classification and continuous candidate combination
-- (spec wheel-contact-edge-force §3.3, §5.1).

local ContactSolve = require("../src/ContactSolve")
local StepGeometry = require("./StepGeometry")
local Suspension = require("../src/Suspension")
local Units = require("../src/Units")
local WheelContact = require("../src/WheelContact")

local TUNE: Suspension.SuspensionCornerTune = {
	naturalFrequencyHz = 1.55,
	dampingRatioBump = 0.52,
	dampingRatioRebound = 0.80,
	restLengthMeters = 0.42,
	bumpStopRatio = 0.82,
	bumpStopStiffnessRatio = 2.5,
}
local RADIUS_M = 0.34
local MARGIN_M = 0.55
local STEP_H = 0.20

local function newOutput(): Suspension.CornerOutput
	return Suspension.solveCorner(Suspension.calibrateCorner(1, TUNE), TUNE, {
		grounded = false,
		hitDistanceMeters = 0,
		compressionVelocityMs = 0,
		surfaceNormalDotUp = 1,
	}, 0)
end

local function newCandidates(): { WheelContact.ContactCandidate }
	return {
		{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
		{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
	}
end

-- Candidates for a level wheel whose centre is `s` m past the corner of a 0.20 m step (over the
-- low floor), the origin `originY` m above the floor: sphere sweep plus centre ray.
local function stepCandidates(
	s: number,
	originY: number,
	cands: { WheelContact.ContactCandidate }
): number
	local boxes: { StepGeometry.Box } = {
		{ x0 = -100, x1 = 100, y0 = -1, y1 = 0 },
		{ x0 = -100, x1 = 0, y0 = 0, y1 = STEP_H },
	}
	local sphere = StepGeometry.sweepCircle(
		boxes,
		s,
		originY,
		0,
		-1,
		RADIUS_M,
		MARGIN_M + TUNE.restLengthMeters,
		StepGeometry.newHit()
	)
	local count = 0
	if sphere.hit then
		count += 1
		cands[count].hitDistanceMeters = sphere.distance - MARGIN_M
		cands[count].normalDotUp = sphere.ny
	end
	local ray = StepGeometry.castRay(
		boxes,
		s,
		originY,
		0,
		-1,
		MARGIN_M + TUNE.restLengthMeters + RADIUS_M,
		StepGeometry.newHit()
	)
	if ray.hit then
		count += 1
		cands[count].hitDistanceMeters = ray.distance - RADIUS_M - MARGIN_M
		cands[count].normalDotUp = ray.ny
	end
	return count
end

local function register(Harness: any)
	Harness.test("WheelContact: support weights, shared C_MIN boundary and states", function()
		local expected = { { 0.249, 0 }, { 0.25, 0 }, { 0.251, 0.004 }, { 0.47, 0.88 } }
		for _, case in expected do
			Harness.assertNear(WheelContact.normalWeight(case[1]), case[2], 1e-9, "w_c")
		end
		Harness.assertEqual(WheelContact.normalWeight(0.5), 1, "w_c(0.50)")
		Harness.assertEqual(WheelContact.normalWeight(1), 1, "w_c(1)")
		Harness.assertEqual(WheelContact.normalWeight(0 / 0), 0, "w_c(NaN)")
		for _, case in { { -0.151, 0 }, { -0.15, 0 }, { -0.125, 0.5 }, { -0.1, 1 }, { 0.3, 1 } } do
			Harness.assertNear(WheelContact.envelopeWeight(case[1]), case[2], 1e-9, "w_e")
		end

		local L = TUNE.restLengthMeters
		Harness.assertEqual(WheelContact.classify(0.249, 0.2, L), WheelContact.BLOCKED, "c 0.249")
		Harness.assertEqual(WheelContact.classify(0.25, 0.2, L), WheelContact.BLOCKED, "c 0.250")
		Harness.assertEqual(WheelContact.classify(0.251, 0.2, L), WheelContact.SUPPORTED, "c 0.251")
		Harness.assertEqual(WheelContact.classify(1, -0.151, L), WheelContact.BLOCKED, "h -0.151")
		Harness.assertEqual(WheelContact.classify(1, -0.149, L), WheelContact.SUPPORTED, "h -0.149")
		Harness.assertEqual(WheelContact.classify(1, L + 1e-6, L), WheelContact.AIRBORNE, "h > L")
		Harness.assertEqual(WheelContact.classify(1, 0 / 0, L), WheelContact.AIRBORNE, "NaN")

		local fx, fy, fz = WheelContact.forceVector(0, 1, 0, 1000)
		Harness.assertEqual(fx + fz, 0, "force along world up has no horizontal part")
		Harness.assertEqual(fy, 1000, "force magnitude")
	end)

	Harness.test("WheelContact: support direction comes from the face, never the edge", function()
		-- Contact under the centre: probed in place, with no inset.
		local ux, uy, uz = WheelContact.probeOrigin(1, 0, 2, 1, 2)
		Harness.assertEqual(ux + uz, 3, "no inset under the centre")
		Harness.assertNear(uy, 0.05, 1e-12, "rise under the centre")
		-- Contact 0.16 m ahead (-Z) of the centre: probe 1 cm further ahead, 5 cm above.
		local ox, oy, oz = WheelContact.probeOrigin(0, 0.2, -0.16, 0, 0)
		Harness.assertNear(ox, 0, 1e-12, "probe x")
		Harness.assertNear(oy, 0.25, 1e-12, "probe rise")
		Harness.assertNear(oz, -0.17, 1e-12, "probe inset")

		local x, y, z = WheelContact.supportDirection(true, 0, 2, 0)
		Harness.assertEqual(x + z, 0, "level face: no horizontal part")
		Harness.assertNear(y, 1, 1e-12, "normalised")
		x, y, z = WheelContact.supportDirection(true, 0.5, math.sqrt(3) / 2, 0)
		Harness.assertNear(x, 0.5, 1e-12, "30 deg slope keeps its normal")
		x, y, z = WheelContact.supportDirection(true, 0.97, 0.24, 0)
		Harness.assertEqual(y, 1, "wall face falls back to world up")
		x, y, z = WheelContact.supportDirection(false, 0.6, 0.8, 0)
		Harness.assertEqual(x, 0, "probe miss falls back to world up")
		x, y, z = WheelContact.supportDirection(true, 0 / 0, 0 / 0, 0)
		Harness.assertEqual(y, 1, "NaN falls back to world up")
	end)

	Harness.test("WheelContact: a 30 deg tilted chassis gets no support from a wall", function()
		local cal = Suspension.calibrateCorner(360, TUNE)
		local reach = MARGIN_M + TUNE.restLengthMeters
		-- Strut axis tilted 30 deg toward +x: the sweep runs along -u = (0.5, -0.866).
		local ux, uy = -0.5, math.sqrt(3) / 2
		local function tiltedCandidates(boxes: { StepGeometry.Box }, ox: number, oy: number)
			local cands = newCandidates()
			local count = 0
			local sphere = StepGeometry.sweepCircle(
				boxes,
				ox,
				oy,
				-ux,
				-uy,
				RADIUS_M,
				reach,
				StepGeometry.newHit()
			)
			if sphere.hit then
				count += 1
				cands[count].hitDistanceMeters = sphere.distance - MARGIN_M
				cands[count].normalDotUp =
					WheelContact.supportCosine(sphere.nx * ux + sphere.ny * uy, sphere.ny)
			end
			local ray = StepGeometry.castRay(
				boxes,
				ox,
				oy,
				-ux,
				-uy,
				reach + RADIUS_M,
				StepGeometry.newHit()
			)
			if ray.hit then
				count += 1
				cands[count].hitDistanceMeters = ray.distance - RADIUS_M - MARGIN_M
				cands[count].normalDotUp =
					WheelContact.supportCosine(ray.nx * ux + ray.ny * uy, ray.ny)
			end
			return cands, count, sphere
		end
		local floor: StepGeometry.Box = { x0 = -100, x1 = 100, y0 = -1, y1 = 0 }

		-- Wall 1.18 m high whose -x face is hit inside the travel: n = (-1, 0), n.u = 0.5.
		local wallBoxes = { floor, { x0 = 0, x1 = 1, y0 = 0, y1 = 1.18 } :: StepGeometry.Box }
		local cands, count, sphere = tiltedCandidates(wallBoxes, -0.69, 1.2)
		Harness.assertTrue(sphere.hit and sphere.nx < -0.99, "sphere hits the vertical face")
		Harness.assertNear(sphere.nx * ux + sphere.ny * uy, 0.5, 1e-9, "strut cosine alone is 0.5")
		Harness.assertTrue(cands[1].hitDistanceMeters <= TUNE.restLengthMeters, "within travel")
		local out = newOutput()
		local state = ContactSolve.solveCandidatesInto(cal, TUNE, cands, count, 0, 1 / 60, out)
		Harness.assertEqual(state, WheelContact.BLOCKED, "tilted wall: blocked")
		Harness.assertEqual(out.normalForceN, 0, "tilted wall: no load")
		Harness.assertEqual(out.supportWeight, 0, "tilted wall: no support weight")

		-- Same tilt over a 0.25 m step corner whose top is reachable: still supported.
		local stepBoxes = { floor, { x0 = 0, x1 = 2, y0 = 0, y1 = 0.25 } :: StepGeometry.Box }
		cands, count, sphere = tiltedCandidates(stepBoxes, -0.38, 1.2)
		Harness.assertTrue(
			sphere.hit and sphere.nx < -0.01 and sphere.ny > 0.9,
			"sphere hits the corner"
		)
		state = ContactSolve.solveCandidatesInto(cal, TUNE, cands, count, 0, 1 / 60, out)
		Harness.assertEqual(state, WheelContact.SUPPORTED, "corner with reachable top: supported")
		Harness.assertTrue(out.normalForceN > 0, "corner with reachable top carries load")
	end)

	Harness.test("WheelContact: tire load floor and ARB transfer follow the weight", function()
		Harness.assertEqual(WheelContact.tireLoadN(0, 0, 5000), 0, "W = 0 gives no tire load")
		Harness.assertNear(WheelContact.tireLoadN(0, 0.004, 5000), 7, 1e-9, "W = 0.004")
		Harness.assertEqual(WheelContact.tireLoadN(4000, 1, 5000), 4000, "W = 1 keeps the load")
		Harness.assertEqual(WheelContact.tireLoadN(0, 1, 5000), 1750, "W = 1 rebound floor")
		Harness.assertEqual(WheelContact.arbScale(0, 1), 0, "unsupported side blocks ARB")
		Harness.assertNear(WheelContact.arbScale(0.004, 1), 0.004, 1e-12, "small weight")
		Harness.assertEqual(WheelContact.arbScale(1, 1), 1, "full ARB")
		-- Saturation: clamp to the donor load first, then scale (1000 N raw, 100 N donor, W 0.2).
		Harness.assertNear(
			WheelContact.arbTransferN(1000, 4000, 100, 1, 0.2),
			20,
			1e-9,
			"+ saturated"
		)
		Harness.assertNear(
			WheelContact.arbTransferN(-1000, 100, 4000, 0.2, 1),
			-20,
			1e-9,
			"- saturated"
		)
		Harness.assertNear(WheelContact.arbTransferN(50, 4000, 100, 1, 1), 50, 1e-9, "unsaturated")
		Harness.assertEqual(
			WheelContact.arbTransferN(1000, 4000, 100, 0, 1),
			0,
			"W = 0: no transfer"
		)
		Harness.assertEqual(WheelContact.supportCosine(0.5, 0), 0, "vertical face: 0")
		Harness.assertEqual(WheelContact.supportCosine(0.9, 0.95), 0.9, "min of both")
		Harness.assertEqual(WheelContact.supportCosine(0 / 0, 1), 0, "NaN: 0")
	end)

	Harness.test(
		"WheelContact: first contact sets travel, the strongest support sets load",
		function()
			local cal = Suspension.calibrateCorner(360, TUNE)
			local cands = newCandidates()
			cands[1].hitDistanceMeters, cands[1].normalDotUp = 0.20, 0.41 -- steep edge, first
			cands[2].hitDistanceMeters, cands[2].normalDotUp = 0.25, 1.0 -- floor, deeper
			local out = newOutput()
			local state, first, best =
				ContactSolve.solveCandidatesInto(cal, TUNE, cands, 2, 0, 1 / 60, out)
			Harness.assertEqual(state, WheelContact.SUPPORTED, "supported")
			Harness.assertEqual(first, 1, "edge is the first contact")
			Harness.assertNear(out.wheelTravelMeters, 0.20, 1e-12, "travel from first contact")
			local edge = Suspension.solveCorner(cal, TUNE, {
				grounded = true,
				hitDistanceMeters = 0.20,
				compressionVelocityMs = 0,
				surfaceNormalDotUp = 0.41,
			}, 1 / 60)
			local floor = Suspension.solveCorner(cal, TUNE, {
				grounded = true,
				hitDistanceMeters = 0.25,
				compressionVelocityMs = 0,
				surfaceNormalDotUp = 1,
			}, 1 / 60)
			local expectedBest = if edge.normalForceN >= floor.normalForceN then 1 else 2
			Harness.assertEqual(best, expectedBest, "load from the stronger support")
			Harness.assertNear(
				out.normalForceN,
				math.max(edge.normalForceN, floor.normalForceN),
				1e-9,
				"load is the weighted max"
			)

			cands[1].normalDotUp, cands[2].normalDotUp = 0.2, 0.1
			state = ContactSolve.solveCandidatesInto(cal, TUNE, cands, 2, 0, 1 / 60, out)
			Harness.assertEqual(state, WheelContact.BLOCKED, "walls only: blocked")
			Harness.assertEqual(out.normalForceN, 0, "blocked: no load")
			state = ContactSolve.solveCandidatesInto(cal, TUNE, cands, 0, 0, 1 / 60, out)
			Harness.assertEqual(state, WheelContact.AIRBORNE, "no candidate: airborne")
		end
	)

	Harness.test(
		"WheelContact: load is continuous across the floor/edge handoff of a step",
		function()
			local cal = Suspension.calibrateCorner(360, TUNE)
			local cands = newCandidates()
			local out = newOutput()
			local maxJump = 0.02 * cal.cornerMassKg * Units.GRAVITY_EARTH_MS2
			-- Origin height that keeps the floor and the edge within reach around s*.
			local originY = RADIUS_M + MARGIN_M + 0.30
			local sStar = math.sqrt(RADIUS_M * RADIUS_M - (RADIUS_M - STEP_H) ^ 2)
			Harness.assertNear(sStar, 0.310, 5e-4, "handoff offset s*")

			local prev: number? = nil
			local atStar, floorAtStar = 0, 0
			-- 0.1 mm steps: a continuous load changes by far less than the bound, a jump does not.
			for i = 0, 1200 do
				local s = 0.25 + i * 0.0001
				local count = stepCandidates(s, originY, cands)
				local state =
					ContactSolve.solveCandidatesInto(cal, TUNE, cands, count, 0, 1 / 60, out)
				Harness.assertEqual(
					state,
					WheelContact.SUPPORTED,
					string.format("supported at %.3f", s)
				)
				if prev ~= nil then
					Harness.assertTrue(
						math.abs(out.normalForceN - prev) <= maxJump,
						string.format("load jump at s=%.3f: %.1f N", s, out.normalForceN - prev)
					)
				end
				prev = out.normalForceN
				if math.abs(s - sStar) < 5e-5 then
					atStar = out.normalForceN
					floorAtStar = Suspension.solveCorner(cal, TUNE, {
						grounded = true,
						hitDistanceMeters = originY - RADIUS_M - MARGIN_M,
						compressionVelocityMs = 0,
						surfaceNormalDotUp = 1,
					}, 1 / 60).normalForceN
				end
			end
			Harness.assertNear(
				atStar,
				floorAtStar,
				0.01 * floorAtStar,
				"load at s* equals floor load"
			)
		end
	)
end

return table.freeze({ register = register })
