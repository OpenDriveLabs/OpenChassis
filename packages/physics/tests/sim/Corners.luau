--!strict
-- Four independent struts. The only step lane is straight and symmetric.

local Body = require("./Body")
local Default = require("../PropertyGen").defaultTune
local Geometry = require("../StepGeometry")
local Physics = require("../../src")
local Suspension, WheelContact = Physics.Suspension, Physics.WheelContact
local cfg, arb = Default.ShapecastSuspension, Default.Simcade.arbCamber

export type Road = { normal: vector, boxes: { Geometry.Box }? }
export type Corner = {
	front: boolean,
	left: boolean,
	mount: vector,
	arm: vector,
	tune: Physics.SuspensionCornerTune,
	cal: Physics.CornerCalibration,
	output: Physics.CornerOutput,
	camber: number,
	steer: number,
	omega: number,
	slip: number,
	absScale: number,
	onStep: boolean,
}

local Corners = {}

-- Shared/SuspensionCornerInit.luau:109-125,142-188,201-206.
function Corners.new(i: number, speed: number): Corner
	local front, left = i <= 2, i % 2 == 1
	local axle = if front then "Front" else "Rear"
	local tune: Physics.SuspensionCornerTune = {
		naturalFrequencyHz = cfg[axle .. "FrequencyHz"],
		dampingRatioBump = cfg[axle .. "DampingBump"],
		dampingRatioRebound = cfg[axle .. "DampingRebound"],
		restLengthMeters = cfg[axle .. "RestLengthMeters"],
		bumpStopRatio = cfg.BumpStopRatio,
		bumpStopStiffnessRatio = cfg.BumpStopStiffnessRatio,
	}
	local fm, rm = Suspension.computeCornerMasses(Default.Weight, Default.WeightDist / 100, 2, 2)
	local cal = Suspension.calibrateCorner(if front then fm else rm, tune, Body.gravity)
	local travel = tune.restLengthMeters - cal.staticSagMeters
	local mount = vector.create(
		if left then -Body.track / 2 else Body.track / 2,
		travel - Body.cg,
		if front then -Body.front else -Body.rear
	)
	return {
		front = front,
		left = left,
		mount = mount,
		arm = mount,
		tune = tune,
		cal = cal,
		output = Suspension.solveCorner(cal, tune, {
			grounded = true,
			hitDistanceMeters = travel,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}, 0),
		camber = 0,
		steer = 0,
		omega = speed / Body.radius,
		slip = 0,
		absScale = 1,
		onStep = false,
	}
end

local sphere, ray = Geometry.newHit(), Geometry.newHit()
local stepHit = { false, false }
local candidates: { Physics.ContactCandidate } = {
	{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
	{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
}

-- Shared/WheelContactQuery.luau:53-86 and StepTraversal.luau:80-111.
-- A horizontal step top and the fallback both resolve to world up.
local function query(road: Road, p: vector, up: vector, rest: number): number
	local boxes = road.boxes
	if not boxes then
		local dot = vector.dot(road.normal, up)
		if dot <= 0 then
			return 0
		end
		candidates[1].hitDistanceMeters = (vector.dot(p, road.normal) - Body.radius) / dot
		candidates[1].normalDotUp = WheelContact.supportCosine(dot, road.normal.y)
		stepHit[1] = false
		return 1
	end
	local margin = cfg.CastStartMarginMeters
	local origin = p + up * margin
	local reach = margin + rest
	Geometry.sweepCircle(boxes, -origin.z, origin.y, up.z, -up.y, Body.radius, reach, sphere)
	Geometry.castRay(boxes, -origin.z, origin.y, up.z, -up.y, reach + Body.radius, ray)
	local count = 0
	for _, hit in { sphere, ray } do
		if hit.hit then
			count += 1
			candidates[count].hitDistanceMeters = hit.distance
				- margin
				- (if hit == ray then Body.radius else 0)
			candidates[count].normalDotUp =
				WheelContact.supportCosine(hit.ny * up.y - hit.nx * up.z, hit.ny)
			stepHit[count] = hit.box == 2
		end
	end
	return count
end

-- Shared/SuspensionRuntime.luau:26-51.
local function transfer(left: Corner, right: Corner, stiffness: number, dt: number)
	local l, r = left.output, right.output
	if not (l.grounded and r.grounded) or stiffness <= 0 then
		return
	end
	local force = WheelContact.arbTransferN(
		Suspension.computeArbForceN(l.compressionMeters, r.compressionMeters, stiffness),
		l.normalForceN,
		r.normalForceN,
		l.supportWeight,
		r.supportWeight
	)
	l.normalForceN = math.max(0, l.normalForceN + force)
	r.normalForceN = math.max(0, r.normalForceN - force)
	l.normalImpulseNs, r.normalImpulseNs = l.normalForceN * dt, r.normalForceN * dt
end

-- Shared/SuspensionRuntime.luau:92-167.
function Corners.step(corners: { Corner }, body: Body.State, road: Road, dt: number)
	for _, c in corners do
		c.arm = body.right * c.mount.x + body.up * c.mount.y - body.forward * c.mount.z
		local count = query(road, body.position + c.arm, body.up, c.tune.restLengthMeters)
		local compression = -vector.dot(Body.velocityAt(body, c.arm), body.up)
		local _, first = Physics.ContactSolve.solveCandidatesInto(
			c.cal,
			c.tune,
			candidates,
			count,
			compression,
			dt,
			c.output
		)
		c.onStep = first > 0 and stepHit[first]
		c.camber = Suspension.computeDynamicCamberRad(
			if c.front then arb.frontStaticCamberDeg else arb.rearStaticCamberDeg,
			if c.front then arb.frontCamberGainDegPerM else arb.rearCamberGainDegPerM,
			c.output.compressionMeters,
			c.cal.staticSagMeters,
			c.left
		)
	end
	transfer(corners[1], corners[2], arb.frontArbStiffnessNm, dt)
	transfer(corners[3], corners[4], arb.rearArbStiffnessNm, dt)
	for _, c in corners do
		Body.apply(body, c.arm, road.normal * c.output.normalForceN)
	end
end

return table.freeze(Corners)
