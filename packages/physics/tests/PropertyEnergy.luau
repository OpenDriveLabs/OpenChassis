--!strict
-- Mechanical energy of the property-test vehicle.

local Physics = require("../src")
local PropertyVehicle = require("./PropertyVehicle")

local Suspension = Physics.Suspension

local GRAVITY = Physics.Units.GRAVITY_EARTH_MS2
local POTENTIAL_SAMPLES = 400

local PropertyEnergy = {}

-- Potential of the static (zero damper velocity) suspension force, tabulated from the solver itself
-- so bump stops, force caps and the over-travel support fade (spec wheel-contact-edge-force §3.3)
-- are included exactly. Returns J as a function of compression; past the fade the force is zero,
-- so the potential stays constant.
local function springPotential(
	c: PropertyVehicle.Corner,
	dt: number
): (compression: number) -> number
	local rest = c.tune.restLengthMeters
	local span = rest + Physics.WheelContact.OVER_TRAVEL_M
	local step = span / POTENTIAL_SAMPLES
	local energy, force = { 0 }, { 0 }
	for i = 0, POTENTIAL_SAMPLES do
		local out = Suspension.solveCorner(c.calibration, c.tune, {
			grounded = true,
			hitDistanceMeters = rest - i * step,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}, dt)
		force[i + 1] = out.normalForceN
		if i > 0 then
			energy[i + 1] = energy[i] + 0.5 * (force[i] + force[i + 1]) * step
		end
	end
	return function(compression: number): number
		if compression <= 0 then
			return 0
		elseif compression >= span then
			return energy[#energy]
		end
		local index = math.floor(compression / step)
		local t = compression / step - index
		return energy[index + 1] + (energy[index + 2] - energy[index + 1]) * t
	end
end

-- Mechanical energy in J: kinetic (body and wheels), spring and gravity potential.
function PropertyEnergy.meter(v: PropertyVehicle.Vehicle, dt: number): () -> number
	local potentials = {}
	for i, c in v.corners do
		potentials[i] = springPotential(c, dt)
	end
	local wheelInertia = math.max(v.scenario.tune.pacejka.wheelInertiaKgm2, 0.05)
	return function(): number
		local total = 0.5 * v.mass * (v.vx * v.vx + v.vy * v.vy)
		total += 0.5 * v.inertia[4] * v.yawRate * v.yawRate
		for i = 1, 3 do
			total += 0.5 * v.inertia[i] * v.qDot[i] * v.qDot[i]
		end
		for i, c in v.corners do
			local height = v.q[1] + c.ahead * v.q[2] + c.right * v.q[3]
			total += potentials[i](c.tune.restLengthMeters - height) + c.mass * GRAVITY * height
			total += 0.5 * wheelInertia * c.omega * c.omega
		end
		return total
	end
end

return table.freeze(PropertyEnergy)
