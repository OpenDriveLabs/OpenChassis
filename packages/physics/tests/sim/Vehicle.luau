--!strict
-- Default car with virtual input, no plugin modifiers or entry grace.

local Body = require("./Body")
local Corners = require("./Corners")
local Default = require("../PropertyGen").defaultTune
local Physics = require("../../src")
local Steering, Powertrain, Assists = Physics.Steering, Physics.Powertrain, Physics.Assists
local sim, pt, steering = Default.Simcade, Default.BasicPowertrain, Default.BasicSteering
local surface = Physics.SurfaceMap.resolve("Concrete", 0, sim.tireCompound)

export type Input = {
	throttle: number,
	brake: number,
	steer: number,
	manual: boolean?,
	park: boolean?,
}
export type State = {
	body: Body.State,
	road: Corners.Road,
	corners: { Corners.Corner },
	powertrain: Physics.PowertrainState,
	assists: Physics.AssistsOutput,
	steer: number,
}

local Vehicle = {}

-- Client/DriveStateInit.luau:62-103. Default drives all four corners.
function Vehicle.new(road: Corners.Road, speed: number?): State
	assert(
		Default.Config == "AWD" and Default.TransModes[1] == "Auto",
		"expected Default AWD automatic"
	)
	local v = speed or 0
	local corners: { Corners.Corner } = {}
	for i = 1, 4 do
		corners[i] = Corners.new(i, v)
	end
	return {
		body = Body.new(road.normal, v),
		road = road,
		corners = corners,
		powertrain = Powertrain.createState(pt),
		assists = Assists.createOutput(4),
		steer = 0,
	}
end

-- Client/VehicleDriveController.luau:88-127.
local function steer(car: State, target: number, speed: number, dt: number): number
	car.steer = Steering.stepSteerInput(car.steer, target, speed, steering, dt)
	local angle = car.steer * Steering.computeMaxSteerRad(steering, speed)
	car.corners[1].steer, car.corners[2].steer =
		Steering.computeAckermannAngles(angle, Body.wheelbase, Body.track, steering.ackermannFactor)
	return angle
end

-- Client/VehicleDriveController.luau:129-226.
local function drive(car: State, input: Input, dt: number): Physics.PowertrainOutput
	local b = car.body
	local speed = vector.magnitude(b.velocity)
	local forward = vector.dot(b.velocity, b.forward)
	local sum = 0
	local grounded, slips = {}, {}
	for i, c in car.corners do
		sum += math.abs(c.omega)
		grounded[i] = c.output.grounded and c.output.normalForceN > 0
		slips[i] = c.slip
	end
	local angle = steer(car, input.steer, speed, dt)
	Assists.evaluateInto(sim.assists, {
		speedMs = speed,
		forwardSpeedMs = forward,
		yawRateRadSec = -b.omega.y,
		steerAngleRad = angle,
		wheelbaseMeters = Body.wheelbase,
		throttleInput = input.throttle,
		brakeInput = input.brake,
		gear = car.powertrain.gear,
		absOverrideEnabled = Default.ABSEnabled,
		tcsOverrideEnabled = Default.TCSEnabled,
		escOverrideEnabled = Default.ESCEnabled and Default.TCSEnabled,
		cornerCount = 4,
		cornerGrounded = grounded,
		cornerSlipRatio = slips,
		cornerIsFront = { true, true, false, false },
		cornerIsLeft = { true, false, true, false },
		cornerDriven = { true, true, true, true },
	}, car.assists)
	local out = Powertrain.step(car.powertrain, pt, {
		rawThrottle = input.throttle,
		rawBrake = input.brake,
		forwardSpeedMs = forward,
		driveWheelAvgRadSec = sum / 4,
		autoMode = not input.manual,
		transMode = if input.manual then "Manual" else "Auto",
		torqueMultiplier = car.assists.throttleScale,
		launchControlActive = car.assists.launchActive,
		launchRpm = sim.assists.launchRpm,
		pBrake = input.park == true,
		clutchHeld = false,
		shiftUpQueued = false,
		shiftDownQueued = false,
		isOn = Default.AutoStart and (Default.Engine or Default.Electric),
	}, dt)
	if math.abs(out.aeroDragN) > 1e-4 then
		Body.apply(b, vector.zero, b.forward * out.aeroDragN)
	end
	return out
end

-- Client/CornerTractionStep.luau:66-111. ABS releases immediately, recovers exponentially.
local function torques(
	c: Corners.Corner,
	i: number,
	a: Physics.AssistsOutput,
	out: Physics.PowertrainOutput,
	dt: number
): (number, number)
	local bias = math.clamp(pt.driveBias, 0, 1)
	local driveShare = if c.front then 1 - bias else bias
	local brakeBias = math.clamp(pt.brakeBias, 0.1, 0.9)
	local brakeShare = if c.front then brakeBias else 1 - brakeBias
	local parkBias = math.clamp(pt.pBrakeBias, 0, 1)
	local parkShare = if c.front then parkBias else 1 - parkBias
	local target = a.cornerBrakeScale[i]
	c.absScale = math.min(target, c.absScale + (target - c.absScale) * (1 - math.exp(-10 * dt)))
	local brake = (out.serviceBrakeTorqueNm * brakeShare / 2 + a.cornerEscBrakeNm[i]) * c.absScale
		+ out.pBrakeTorqueNm * parkShare / 2
		+ out.engineBrakeTorqueNm * driveShare / 2
	return out.wheelDriveTorqueNm * driveShare / 2, brake
end

-- Client/CornerTractionStep.luau:112-212. Tire force acts at the wheel centre.
local function traction(car: State, out: Physics.PowertrainOutput, dt: number)
	local b = car.body
	local n = if vector.dot(car.road.normal, b.up) >= 0.8 then car.road.normal else b.up
	for i, c in car.corners do
		local driveNm, brakeNm = torques(c, i, car.assists, out, dt)
		local o = c.output
		local load = if o.grounded
			then Physics.WheelContact.tireLoadN(o.normalForceN, o.supportWeight, o.springForceN)
			else 0
		local arm = c.arm - b.up * o.wheelTravelMeters
		local base = b.forward * math.cos(c.steer) + b.right * math.sin(c.steer)
		local tangent = base - n * vector.dot(base, n)
		local grounded = load > 0 and vector.magnitude(tangent) >= 1e-4
		local forward = if grounded then vector.normalize(tangent) else vector.zero
		local right = if grounded then vector.normalize(vector.cross(forward, n)) else vector.zero
		local velocity = Body.velocityAt(b, arm)
		local tire = Physics.PacejkaTire.solveCorner(sim.pacejkaTire, {
			grounded = grounded,
			normalForceN = load,
			cornerMassKg = c.cal.cornerMassKg,
			wheelRadiusMeters = Body.radius,
			wheelOmegaRadSec = c.omega,
			camberRad = c.camber,
			vLongMs = vector.dot(velocity, forward),
			vLatMs = vector.dot(velocity, right),
			surfaceGripScale = surface.gripScale,
			surfaceStiffnessScale = surface.stiffnessScale,
			surfaceRollingScale = surface.rollingScale,
			driveTorqueNm = driveNm,
			brakeTorqueNm = brakeNm,
			externalAccelLongMs2 = -Body.gravity * forward.y,
			externalAccelLatMs2 = -Body.gravity * right.y,
		}, dt)
		c.omega, c.slip = tire.wheelOmegaNextRadSec, tire.slipRatio
		assert(math.abs(c.omega) + math.abs(c.slip) < math.huge, "non-finite tire")
		Body.apply(b, arm, forward * tire.fxN + right * tire.fyN)
	end
end

-- Client/DriveSession.luau:146-181. The caller supplies the actual frame dt.
function Vehicle.step(car: State, input: Input, dt: number): number
	Corners.step(car.corners, car.body, car.road, dt)
	local out = drive(car, input, dt)
	traction(car, out, dt)
	Body.advance(car.body, dt)
	return out.wheelDriveTorqueNm
end

return table.freeze(Vehicle)
