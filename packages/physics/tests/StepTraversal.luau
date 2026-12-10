--!strict
-- Pitch-plane 2-axle rigid body coasting over a plateau (spec wheel-contact-edge-force §5.1).
-- Contacts come from `StepGeometry` (circle sweep + centre ray), go through the real
-- `ContactSolve.solveCandidatesInto` and are applied as `WheelContact.forceVector` along the
-- support-face direction, or along the strut axis or edge normal as negative controls.
-- Tires are free rolling with no drive.

local ContactSolve = require("../src/ContactSolve")
local StepGeometry = require("./StepGeometry")
local Suspension = require("../src/Suspension")
local Units = require("../src/Units")
local WheelContact = require("../src/WheelContact")

export type ForceMode = "strut" | "edgeNormal" | "supportFace"

export type Result = {
	entryKLong: number,
	maxKLong: number,
	wSusLong: number,
	entryEnergy: number,
	exitEnergy: number,
	profileWork: number,
	finished: boolean,
	minTravel: number,
	driftMeters: number,
	peakSpeedMs: number,
}

local GRAVITY = Units.GRAVITY_EARTH_MS2
local MASS, FRONT_RATIO, WHEELBASE = 1440, 0.44, 2.7
local RADIUS, MARGIN, COM_ABOVE_MOUNT = 0.34, 0.55, 0.2
local PLATEAU_X0, PLATEAU_LEN = 6.0, 3.0

local function axleTune(hz: number): Suspension.SuspensionCornerTune
	return {
		naturalFrequencyHz = hz,
		dampingRatioBump = 0.52,
		dampingRatioRebound = 0.80,
		restLengthMeters = 0.42,
		bumpStopRatio = 0.82,
		bumpStopStiffnessRatio = 2.5,
	}
end

type Axle = {
	ahead: number,
	tune: Suspension.SuspensionCornerTune,
	cal: Suspension.CornerCalibration,
	cands: { WheelContact.ContactCandidate },
	normals: { { number } },
	out: Suspension.CornerOutput,
}

local StepTraversal = {}

local function newAxle(ahead: number, mass: number, hz: number): Axle
	local tune = axleTune(hz)
	local cal = Suspension.calibrateCorner(mass, tune)
	return {
		ahead = ahead,
		tune = tune,
		cal = cal,
		cands = {
			{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
			{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
		},
		normals = { { 0, 1 }, { 0, 1 } },
		out = Suspension.solveCorner(cal, tune, {
			grounded = false,
			hitDistanceMeters = 0,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}, 0),
	}
end

local sphereHit, rayHit = StepGeometry.newHit(), StepGeometry.newHit()

-- Fills the axle's candidates for a mount at (px, py) with strut axis (ux, uy).
local function query(
	axle: Axle,
	boxes: { StepGeometry.Box },
	px: number,
	py: number,
	ux: number,
	uy: number
): number
	local ox, oy = px + ux * MARGIN, py + uy * MARGIN
	local reach = MARGIN + axle.tune.restLengthMeters
	local count = 0
	StepGeometry.sweepCircle(boxes, ox, oy, -ux, -uy, RADIUS, reach, sphereHit)
	if sphereHit.hit then
		count += 1
		axle.cands[count].hitDistanceMeters = sphereHit.distance - MARGIN
		axle.cands[count].normalDotUp =
			WheelContact.supportCosine(sphereHit.nx * ux + sphereHit.ny * uy, sphereHit.ny)
		axle.normals[count][1], axle.normals[count][2] = sphereHit.nx, sphereHit.ny
	end
	StepGeometry.castRay(boxes, ox, oy, -ux, -uy, reach + RADIUS, rayHit)
	if rayHit.hit then
		count += 1
		axle.cands[count].hitDistanceMeters = rayHit.distance - RADIUS - MARGIN
		axle.cands[count].normalDotUp =
			WheelContact.supportCosine(rayHit.nx * ux + rayHit.ny * uy, rayHit.ny)
		axle.normals[count][1], axle.normals[count][2] = rayHit.nx, rayHit.ny
	end
	return count
end

local probeHit = StepGeometry.newHit()

-- Direction of the face that supports the first contact (`WheelContact.probeOrigin` and
-- `supportDirection`, the same steps as the runtime query).
local function supportFace(
	axle: Axle,
	boxes: { StepGeometry.Box },
	first: number,
	px: number,
	py: number,
	ux: number,
	uy: number
): (number, number)
	local nx, ny = axle.normals[first][1], axle.normals[first][2]
	local d = axle.cands[first].hitDistanceMeters + MARGIN
	local cx, cy = px + ux * MARGIN - ux * d, py + uy * MARGIN - uy * d
	local ox, oy = WheelContact.probeOrigin(cx - nx * RADIUS, cy - ny * RADIUS, 0, cx, 0)
	StepGeometry.castRay(boxes, ox, oy, 0, -1, WheelContact.PROBE_LENGTH_M, probeHit)
	local dx, dy = WheelContact.supportDirection(probeHit.hit, probeHit.nx, probeHit.ny, 0)
	return dx, dy
end

-- Static (spring + bump stop) force of the first floor contact, for the spring potential.
local function staticPotential(axle: Axle, travel: number): number
	local steps, energy = 200, 0
	local rest = axle.tune.restLengthMeters
	local h0 = math.clamp(travel, -WheelContact.OVER_TRAVEL_M, rest)
	local dh = (rest - h0) / steps
	local prev = 0
	for i = 1, steps do
		local out = Suspension.solveCorner(axle.cal, axle.tune, {
			grounded = true,
			hitDistanceMeters = rest - i * dh,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}, 1 / 240)
		energy += 0.5 * (prev + out.springForceN + out.bumpStopForceN) * dh
		prev = out.springForceN + out.bumpStopForceN
	end
	return energy
end

-- `startX` (default 0) is the COM position; `duration` (default 30 s) caps the run.
function StepTraversal.run(
	heightM: number,
	speedKmh: number,
	dt: number,
	mode: ForceMode,
	startX: number?,
	duration: number?
): Result
	local boxes: { StepGeometry.Box } = {
		{ x0 = -1000, x1 = 1000, y0 = -1, y1 = 0 },
		{ x0 = PLATEAU_X0, x1 = PLATEAU_X0 + PLATEAU_LEN, y0 = 0, y1 = heightM },
	}
	local lf, lr = WHEELBASE * (1 - FRONT_RATIO), WHEELBASE * FRONT_RATIO
	local axles = {
		newAxle(lf, MASS * FRONT_RATIO, 1.55),
		newAxle(-lr, MASS * (1 - FRONT_RATIO), 1.65),
	}
	local inertia = axles[1].cal.cornerMassKg * lf * lf + axles[2].cal.cornerMassKg * lr * lr

	-- Static ride: each mount sits its sag above full droop; the body starts level.
	local mountY = RADIUS + axles[1].tune.restLengthMeters - axles[1].cal.staticSagMeters
	local x0 = startX or 0
	local x, y, theta = x0, mountY + COM_ABOVE_MOUNT, 0.0
	local vx, vy, omega = Units.kmhToMs(speedKmh), 0.0, 0.0

	local function energyNow(): number
		local e = 0.5 * MASS * (vx * vx + vy * vy)
			+ 0.5 * inertia * omega * omega
			+ MASS * GRAVITY * y
		for _, axle in axles do
			e += staticPotential(axle, axle.out.wheelTravelMeters)
		end
		return e
	end

	local res: Result = {
		entryKLong = 0.5 * MASS * vx * vx,
		maxKLong = 0,
		wSusLong = 0,
		entryEnergy = 0,
		exitEnergy = 0,
		profileWork = 0,
		finished = false,
		minTravel = math.huge,
		driftMeters = 0,
		peakSpeedMs = 0,
	}
	local t, settleClock, peakSpeed = 0, 0, 0
	local started = false
	local limit = duration or 30
	while t < limit do
		local ux, uy = -math.sin(theta), math.cos(theta)
		local fxSum, fySum, torque = 0, -MASS * GRAVITY, 0
		for _, axle in axles do
			-- Mount below the COM, `ahead` along the body's forward axis.
			local rx = axle.ahead * math.cos(theta) - -COM_ABOVE_MOUNT * math.sin(theta)
			local ry = axle.ahead * math.sin(theta) + -COM_ABOVE_MOUNT * math.cos(theta)
			local px, py = x + rx, y + ry
			local vpx, vpy = vx - omega * ry, vy + omega * rx
			local count = query(axle, boxes, px, py, ux, uy)
			local compVel = -(vpx * ux + vpy * uy)
			local _, first, _ = ContactSolve.solveCandidatesInto(
				axle.cal,
				axle.tune,
				axle.cands,
				count,
				compVel,
				dt,
				axle.out
			)
			local fz = axle.out.normalForceN
			local fx, fy
			if mode == "edgeNormal" and first > 0 then
				fx, fy = axle.normals[first][1] * fz, axle.normals[first][2] * fz
			elseif mode == "supportFace" and first > 0 then
				local nx, ny = supportFace(axle, boxes, first, px, py, ux, uy)
				local wx, wy = WheelContact.forceVector(nx, ny, 0, fz)
				fx, fy = wx, wy
			else
				fx, fy = ux * fz, uy * fz
			end
			fxSum += fx
			fySum += fy
			torque += rx * fy - ry * fx
			if first > 0 then
				res.minTravel = math.min(res.minTravel, axle.out.wheelTravelMeters)
				-- Profile work: the static force times the travel change from advancing the contact
				-- geometry under a fixed body pose (finite difference along x).
				local eps = 1e-4
				local count2 = query(axle, boxes, px + eps, py, ux, uy)
				ContactSolve.solveCandidatesInto(
					axle.cal,
					axle.tune,
					axle.cands,
					count2,
					0,
					dt,
					axle.out
				)
				local travelAhead = axle.out.wheelTravelMeters
				query(axle, boxes, px, py, ux, uy)
				ContactSolve.solveCandidatesInto(
					axle.cal,
					axle.tune,
					axle.cands,
					count,
					compVel,
					dt,
					axle.out
				)
				local dhdx = (travelAhead - axle.out.wheelTravelMeters) / eps
				local fStatic = axle.out.springForceN + axle.out.bumpStopForceN
				res.profileWork -= fStatic * axle.out.supportWeight * dhdx * vpx * dt
			end
		end
		if not started then
			res.entryEnergy = energyNow()
			started = true
		end
		res.wSusLong += fxSum * vx * dt
		vx += fxSum / MASS * dt
		vy += fySum / MASS * dt
		omega += torque / inertia * dt
		x += vx * dt
		y += vy * dt
		theta += omega * dt
		t += dt
		res.maxKLong = math.max(res.maxKLong, 0.5 * MASS * vx * vx)
		peakSpeed = math.max(peakSpeed, math.abs(vx))

		local rearX = x - lr
		if rearX > PLATEAU_X0 + PLATEAU_LEN + 2 then
			settleClock += dt
			if settleClock >= 3 then
				res.finished = true
				break
			end
		end
	end
	res.exitEnergy = energyNow()
	res.driftMeters = x - x0
	res.peakSpeedMs = peakSpeed
	return res
end

return table.freeze(StepTraversal)
