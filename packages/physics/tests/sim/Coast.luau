--!strict
-- Matched-distance control for ObstacleEdgeManeuvers.luau:107-205.
local Body = require("./Body")
local Units = require("../../src/Units")
local Vehicle = require("./Vehicle")

local gateKmh = 6
local speed = Units.kmhToMs(gateKmh)
local up = vector.create(0, 1, 0)
local coast = { throttle = 0, brake = 0, steer = 0 }
local face = Body.front + 2
local lane = {
	normal = up,
	boxes = {
		{ x0 = -1000, x1 = 1000, y0 = -1, y1 = 0 },
		{ x0 = face, x1 = face + 3, y0 = 0, y1 = 0.20 },
	},
}

type Sample = { distance: number, kmh: number }

-- ObstacleLaneProbe.luau:35-47, relative to the gate. Both fronts are aligned.
local function distance(car: Vehicle.State): number
	local b = car.body
	local c = car.corners[1]
	local centre = b.position
		+ b.forward * Body.front
		+ b.up * (c.mount.y - c.output.wheelTravelMeters)
	return -centre.z - Body.front
end

-- ObstacleEdgeManeuvers.luau:127-149. Hold endpoint values outside the flat trace.
local function controlAt(trace: { Sample }, d: number): number
	local lo, hi = 1, #trace
	if d <= trace[lo].distance then
		return trace[lo].kmh
	elseif d >= trace[hi].distance then
		return trace[hi].kmh
	end
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if trace[mid].distance < d then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = trace[lo], trace[hi]
	return a.kmh + (b.kmh - a.kmh) * (d - a.distance) / (b.distance - a.distance)
end

-- ObstacleEdgeManeuvers.luau:87-123,156-198,261-263. Start directly at the gate.
local function run(hz: number)
	local dt = 1 / hz
	local flat = Vehicle.new({ normal = up }, speed)
	local trace: { Sample } = { { distance = 0, kmh = gateKmh } }
	local flatDrive = 0
	for _ = 1, 5 * hz do
		flatDrive += math.max(0, Vehicle.step(flat, coast, dt)) * dt
		table.insert(
			trace,
			{ distance = distance(flat), kmh = Units.msToKmh(-flat.body.velocity.z) }
		)
	end
	local car = Vehicle.new(lane, speed)
	local drive = 0
	local b = car.body
	local start = b.position.y
	local rise, minUp, peak, excess, frames = 0, 1, 0, -math.huge, 0
	for _ = 1, 5 * hz do
		drive += math.max(0, Vehicle.step(car, coast, dt)) * dt
		for _, c in car.corners do
			if c.onStep and c.output.normalForceN > 0 then
				frames += 1
				break
			end
		end
		rise = math.max(rise, b.position.y - start)
		minUp = math.min(minUp, b.up.y)
		peak = math.max(peak, Units.msToKmh(math.sqrt(b.velocity.x ^ 2 + b.velocity.z ^ 2)))
		-- Identical gate speeds cancel the two entry-energy terms.
		local reference = math.max(0, controlAt(trace, distance(car)))
		excess = math.max(excess, Units.msToKmh(-b.velocity.z) - reference)
	end
	return {
		flatEnd = trace[#trace].kmh,
		flatDrive = flatDrive,
		peak = peak,
		excess = excess,
		rise = rise,
		minUp = minUp,
		frames = frames,
		drive = drive,
		endKmh = Units.msToKmh(-b.velocity.z),
		distance = distance(car),
	}
end

return table.freeze({ run = run })
