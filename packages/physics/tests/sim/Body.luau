--!strict
-- Test rig and velocity-first rigid body integration (vehicle-sim.md §3).

local Default = require("../PropertyGen").defaultTune
local Units = require("../../src/Units")

-- PropertyVehicle.luau:12. The rig reads wheel size and positions in Studio only
-- (WheelRigBuilder.luau:111, DriveStateInit.luau:47-59, CollisionHullBuilder.luau:138).
local wheelbase, track, radius = 2.7, 1.6, 0.34
local mass = Default.Weight
local fraction = Default.WeightDist / 100
local cg = Units.studsToMeters(Default.CGHeight)
local gravity = Units.studsToMeters(Default.GravComp)
local pitchInertia = mass * fraction * (1 - fraction) * wheelbase ^ 2
local rollInertia = mass * (track / 2) ^ 2

local Body = {
	wheelbase = wheelbase,
	track = track,
	radius = radius,
	front = wheelbase * (1 - fraction),
	rear = -wheelbase * fraction,
	cg = cg,
	gravity = gravity,
}

export type State = {
	position: vector,
	velocity: vector,
	momentum: vector,
	omega: vector,
	forward: vector,
	right: vector,
	up: vector,
	force: vector,
	torque: vector,
}

function Body.new(normal: vector, speed: number): State
	local right = vector.create(1, 0, 0)
	local forward = vector.cross(normal, right)
	return {
		position = normal * (radius + cg),
		velocity = forward * speed,
		momentum = vector.zero,
		omega = vector.zero,
		forward = forward,
		right = right,
		up = normal,
		force = vector.zero,
		torque = vector.zero,
	}
end

function Body.velocityAt(b: State, arm: vector): vector
	return b.velocity + vector.cross(b.omega, arm)
end

function Body.apply(b: State, arm: vector, force: vector)
	b.force += force
	b.torque += vector.cross(arm, force)
end

local function angularVelocity(b: State): vector
	local l = b.momentum
	return b.right * (vector.dot(l, b.right) / pitchInertia)
		+ b.up * (vector.dot(l, b.up) / (pitchInertia + rollInertia))
		+ b.forward * (vector.dot(l, b.forward) / rollInertia)
end

local function worldstep(b: State, dt: number)
	b.velocity += (b.force / mass - vector.create(0, gravity, 0)) * dt
	b.position += b.velocity * dt
	b.momentum += b.torque * dt
	local rotation = angularVelocity(b) * dt
	b.forward = vector.normalize(b.forward + vector.cross(rotation, b.forward))
	local up = b.up + vector.cross(rotation, b.up)
	b.right = vector.normalize(vector.cross(b.forward, up))
	b.up = vector.cross(b.right, b.forward)
end

-- wheel-contact-edge-force.md §3.5. Hold the frame's world forces and torques
-- while the assembly advances. Suspension and tire inputs stay at the frame rate.
function Body.advance(b: State, dt: number)
	local steps = math.max(1, math.round(dt * 240))
	for _ = 1, steps do
		worldstep(b, dt / steps)
	end
	b.omega = angularVelocity(b)
	b.force, b.torque = vector.zero, vector.zero
	assert(vector.magnitude(b.position) + vector.magnitude(b.omega) < math.huge, "non-finite body")
end

return table.freeze(Body)
