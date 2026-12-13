--!strict
-- Input phases from DriveManeuvers.luau:54-159. Each phase continues the same car.

local Units = require("../../src/Units")
local Vehicle = require("./Vehicle")

local Scenarios = {}
local flat = { normal = vector.create(0, 1, 0) }
local idle = { throttle = 0, brake = 0, steer = 0 }
local full = { throttle = 1, brake = 0, steer = 0 }
local brake = { throttle = 0, brake = 1, steer = 0, manual = true }

-- TelemetryRecorder.luau:87-119. Sample acceleration and heading at 20 Hz
-- for comparable peaks. Check attitude and speed every simulation frame.
local function phase(car: Vehicle.State, hz: number, seconds: number, input: Vehicle.Input)
	local b = car.body
	local start = b.position
	local lane = vector.cross(car.road.normal, vector.create(1, 0, 0))
	local previous, velocity = b.position, b.velocity
	local heading = math.atan2(b.forward.x, -b.forward.z)
	local distance, peak, minUp, latG, yaw, drift = 0, 0, 1, 0, 0, 0
	for i = 1, hz * seconds do
		Vehicle.step(car, input, 1 / hz)
		peak = math.max(peak, Units.msToKmh(vector.magnitude(b.velocity)))
		minUp = math.min(minUp, b.up.y)
		drift = math.max(drift, math.abs(vector.dot(b.position - start, lane)))
		if i % (hz / 20) == 0 then
			distance += vector.magnitude(b.position - previous)
			local angle = math.atan2(b.forward.x, -b.forward.z)
			local delta = angle - heading
			yaw += math.atan2(math.sin(delta), math.cos(delta))
			latG = math.max(
				latG,
				math.abs(vector.dot(b.velocity - velocity, b.right)) * 20 / Units.GRAVITY_EARTH_MS2
			)
			previous, velocity, heading = b.position, b.velocity, angle
		end
	end
	return {
		distance = distance,
		peak = peak,
		minUp = minUp,
		latG = latG,
		yaw = math.deg(yaw),
		drift = drift,
		speed = Units.msToKmh(vector.magnitude(b.velocity)),
	}
end

-- DriveManeuvers.luau:24-43, normal pad settle with parking brake.
local function settled(hz: number): Vehicle.State
	local car = Vehicle.new(flat)
	phase(car, hz, 0.5, { throttle = 0, brake = 0, steer = 0, park = true })
	phase(car, hz, 0.1, idle)
	return car
end

-- DriveManeuvers.luau:55-71.
function Scenarios.rest(hz: number)
	local m = phase(settled(hz), hz, 1, idle)
	return { distance = m.distance, minUp = m.minUp }
end

-- DriveManeuvers.luau:73-94.
function Scenarios.acceleration(hz: number)
	local m = phase(settled(hz), hz, 3, full)
	return { peak = m.peak, distance = m.distance, minUp = m.minUp }
end

-- DriveManeuvers.luau:128-152, selecting manual for the stop to avoid reverse.
function Scenarios.stop(hz: number)
	local car = settled(hz)
	local launch = phase(car, hz, 2, full)
	local stop = phase(car, hz, 2.5, brake)
	return {
		peak = launch.peak,
		entry = launch.speed,
		distance = stop.distance,
		speed = stop.speed,
		minUp = math.min(launch.minUp, stop.minUp),
	}
end

-- Same braking input without the launch, so a shift at entry cannot mask the result.
function Scenarios.matchedStop(hz: number)
	local car = Vehicle.new(flat, Units.kmhToMs(50))
	local m = phase(car, hz, 2.5, brake)
	return { distance = m.distance, speed = m.speed, minUp = m.minUp }
end

-- DriveManeuvers.luau:96-126.
function Scenarios.steer(hz: number)
	local car = settled(hz)
	local left = phase(car, hz, 1.5, { throttle = 0.35, brake = 0, steer = -1 })
	local right = phase(car, hz, 1.5, { throttle = 0.35, brake = 0, steer = 1 })
	return {
		left = left.yaw,
		right = right.yaw,
		latG = math.max(left.latG, right.latG),
		minUp = math.min(left.minUp, right.minUp),
	}
end

function Scenarios.hold(hz: number)
	local grade = math.rad(15)
	local car = Vehicle.new({ normal = vector.create(0, math.cos(grade), math.sin(grade)) })
	local m = phase(car, hz, 3, brake)
	return { drift = m.drift, speed = m.speed, minUp = m.minUp }
end

return table.freeze(Scenarios)
