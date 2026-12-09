--!strict
-- Pure 4-corner vehicle on flat ground built only from the physics core: a rigid body with heave,
-- pitch, roll and planar yaw motion, one point mass above each wheel.

local Physics = require("../src")
local PropertyGen = require("./PropertyGen")

local Assists, PacejkaTire = Physics.Assists, Physics.PacejkaTire
local Powertrain, Steering, Suspension = Physics.Powertrain, Physics.Steering, Physics.Suspension

local GRAVITY = Physics.Units.GRAVITY_EARTH_MS2
local WHEELBASE_M, TRACK_M, RADIUS_M = 2.7, 1.6, 0.34

export type Controls = { powered: boolean, throttle: number, brake: number, steer: number }

export type Scenario = {
	tune: PropertyGen.Tune,
	surface: Physics.ResolvedSurfaceGrip,
	-- Initial state: mount height above static ride height, attitude and body-frame motion.
	heaveM: number,
	pitchRad: number,
	rollRad: number,
	forwardMs: number,
	lateralMs: number,
	yawRate: number,
	-- Used only while coasting (`powered = false`).
	coastSteerRad: number,
	coastBrakeNm: number,
}

export type Corner = {
	ahead: number,
	right: number,
	isFront: boolean,
	mass: number,
	tune: Physics.SuspensionCornerTune,
	calibration: Physics.CornerCalibration,
	input: Physics.CornerInput,
	output: Physics.CornerOutput,
	omega: number,
	slip: number,
}

-- state: 1 heave (mount height, m), 2 pitch (nose up), 3 roll (right side up).
export type Vehicle = {
	scenario: Scenario,
	corners: { Corner },
	mass: number,
	inertia: { number },
	q: { number },
	qDot: { number },
	qAccel: { number },
	x: number,
	y: number,
	vx: number,
	vy: number,
	heading: number,
	yawRate: number,
	steerInput: number,
	powertrain: Physics.PowertrainState,
	powertrainOut: Physics.PowertrainOutput?,
	assists: Physics.AssistsOutput,
}

local PropertyVehicle = {}

local function solveVertical(v: Vehicle, qDot: { number }, dt: number)
	local q = v.q
	local sum = { 0, 0, 0 }
	for _, c in v.corners do
		local height = q[1] + c.ahead * q[2] + c.right * q[3]
		c.input.grounded = height <= c.tune.restLengthMeters
		c.input.hitDistanceMeters = height
		c.input.compressionVelocityMs = -(qDot[1] + c.ahead * qDot[2] + c.right * qDot[3])
		Suspension.solveCornerInto(c.calibration, c.tune, c.input, dt, c.output)
		local net = c.output.normalForceN - c.mass * GRAVITY
		sum[1] += net
		sum[2] += net * c.ahead
		sum[3] += net * c.right
	end
	for i = 1, 3 do
		v.qAccel[i] = sum[i] / v.inertia[i]
	end
end

function PropertyVehicle.create(scenario: Scenario, dt: number): Vehicle
	local tune = scenario.tune
	-- The corner calibration clamps to 1 kg per corner, so keep the body in a road-car range.
	local mass = math.clamp(tune.weightKg, 400, 6000)
	local frontRatio = math.clamp(tune.frontRatio, 0.3, 0.7)
	local frontMass, rearMass = Suspension.computeCornerMasses(mass, frontRatio, 2, 2)
	local corners: { Corner } = {}
	local rideHeight = 0
	for i = 1, 4 do
		local isFront = i <= 2
		local cornerTune = if isFront then tune.front else tune.rear
		local cornerMass = if isFront then frontMass else rearMass
		local calibration = Suspension.calibrateCorner(cornerMass, cornerTune)
		rideHeight += (cornerTune.restLengthMeters - calibration.staticSagMeters) / 4
		local input = {
			grounded = true,
			hitDistanceMeters = 0,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}
		corners[i] = {
			ahead = if isFront then WHEELBASE_M * (1 - frontRatio) else -WHEELBASE_M * frontRatio,
			right = if i % 2 == 1 then -TRACK_M / 2 else TRACK_M / 2,
			isFront = isFront,
			mass = cornerMass,
			tune = cornerTune,
			calibration = calibration,
			input = input,
			output = Suspension.solveCorner(calibration, cornerTune, input, 0),
			omega = scenario.forwardMs / RADIUS_M,
			slip = 0,
		}
	end
	local pitchInertia, rollInertia, yawInertia = 0, 0, 0
	for _, c in corners do
		pitchInertia += c.mass * c.ahead * c.ahead
		rollInertia += c.mass * c.right * c.right
		yawInertia += c.mass * (c.ahead * c.ahead + c.right * c.right)
	end
	local v: Vehicle = {
		scenario = scenario,
		corners = corners,
		mass = mass,
		inertia = { mass, pitchInertia, rollInertia, yawInertia },
		q = { rideHeight + scenario.heaveM, scenario.pitchRad, scenario.rollRad },
		qDot = { 0, 0, 0 },
		qAccel = { 0, 0, 0 },
		x = 0,
		y = 0,
		vx = scenario.forwardMs,
		vy = scenario.lateralMs,
		heading = 0,
		yawRate = scenario.yawRate,
		steerInput = 0,
		powertrain = Powertrain.createState(tune.powertrain),
		powertrainOut = nil,
		assists = Assists.createOutput(4),
	}
	solveVertical(v, v.qDot, dt)
	return v
end

function PropertyVehicle.step(v: Vehicle, dt: number, controls: Controls)
	local scenario = v.scenario
	local tune = scenario.tune

	-- Velocity Verlet for heave, pitch and roll.
	local half = { 0, 0, 0 }
	for i = 1, 3 do
		half[i] = v.qDot[i] + 0.5 * dt * v.qAccel[i]
		v.q[i] += dt * half[i]
	end
	solveVertical(v, half, dt)
	for i = 1, 3 do
		v.qDot[i] = half[i] + 0.5 * dt * v.qAccel[i]
	end

	local cos, sin = math.cos(v.heading), math.sin(v.heading)
	local forward = v.vx * cos + v.vy * sin
	local lateral = v.vy * cos - v.vx * sin
	local steer = scenario.coastSteerRad
	local ptOut = v.powertrainOut
	if controls.powered then
		local speed = math.sqrt(v.vx * v.vx + v.vy * v.vy)
		v.steerInput =
			Steering.stepSteerInput(v.steerInput, controls.steer, speed, tune.steering, dt)
		steer = v.steerInput * Steering.computeMaxSteerRad(tune.steering, speed)
		local input: Physics.AssistsInput = {
			speedMs = speed,
			forwardSpeedMs = forward,
			yawRateRadSec = v.yawRate,
			steerAngleRad = steer,
			wheelbaseMeters = WHEELBASE_M,
			throttleInput = controls.throttle,
			brakeInput = controls.brake,
			gear = v.powertrain.gear,
			cornerCount = 4,
			cornerGrounded = {},
			cornerIsFront = { true, true, false, false },
			cornerIsLeft = { true, false, true, false },
			cornerDriven = { true, true, true, true },
			cornerSlipRatio = {},
		}
		local omegaSum = 0
		for i, c in v.corners do
			input.cornerGrounded[i] = c.output.grounded
			input.cornerSlipRatio[i] = c.slip
			omegaSum += c.omega
		end
		Assists.evaluateInto(tune.assists, input, v.assists)
		ptOut = Powertrain.step(v.powertrain, tune.powertrain, {
			rawThrottle = controls.throttle,
			rawBrake = controls.brake,
			forwardSpeedMs = forward,
			driveWheelAvgRadSec = omegaSum / 4,
			autoMode = true,
			transMode = "DCT",
			torqueMultiplier = v.assists.throttleScale,
			launchControlActive = v.assists.launchActive,
			launchRpm = tune.assists.launchRpm,
			pBrake = false,
			clutchHeld = false,
			shiftUpQueued = false,
			shiftDownQueued = false,
			isOn = true,
		}, dt, ptOut)
		v.powertrainOut = ptOut
	end

	local steerLeft, steerRight =
		Steering.computeAckermannAngles(steer, WHEELBASE_M, TRACK_M, tune.steering.ackermannFactor)
	local forceForward = Powertrain.computeAeroDragN(tune.powertrain, forward)
	local forceRight, yawTorque = 0, 0
	for i, c in v.corners do
		local angle = if not c.isFront then 0 elseif c.right < 0 then steerLeft else steerRight
		local cosA, sinA = math.cos(angle), math.sin(angle)
		local long = forward - v.yawRate * c.right
		local lat = lateral + v.yawRate * c.ahead
		local drive, brake = 0, scenario.coastBrakeNm / 4
		if controls.powered and ptOut ~= nil then
			drive = ptOut.wheelDriveTorqueNm / 4
			brake = ptOut.serviceBrakeTorqueNm / 4 * v.assists.cornerBrakeScale[i]
				+ v.assists.cornerEscBrakeNm[i]
				+ ptOut.engineBrakeTorqueNm / 4
		end
		local grounded = c.output.grounded
			and (c.output.normalForceN > 0 or c.output.springForceN > 0)
		local out = PacejkaTire.solveCorner(tune.pacejka, {
			grounded = grounded,
			normalForceN = if grounded
				then math.max(c.output.normalForceN, c.output.springForceN * 0.35)
				else 0,
			cornerMassKg = c.mass,
			wheelRadiusMeters = RADIUS_M,
			vLongMs = long * cosA + lat * sinA,
			vLatMs = lat * cosA - long * sinA,
			wheelOmegaRadSec = c.omega,
			camberRad = Suspension.computeDynamicCamberRad(
				if c.isFront then tune.frontStaticCamberDeg else tune.rearStaticCamberDeg,
				if c.isFront then tune.frontCamberGainDegPerM else tune.rearCamberGainDegPerM,
				c.output.compressionMeters,
				c.calibration.staticSagMeters,
				c.right < 0
			),
			surfaceGripScale = scenario.surface.gripScale,
			surfaceStiffnessScale = scenario.surface.stiffnessScale,
			surfaceRollingScale = scenario.surface.rollingScale,
			driveTorqueNm = drive,
			brakeTorqueNm = brake,
		}, dt)
		c.omega, c.slip = out.wheelOmegaNextRadSec, out.slipRatio
		local bodyForward = out.fxN * cosA - out.fyN * sinA
		local bodyRight = out.fxN * sinA + out.fyN * cosA
		forceForward += bodyForward
		forceRight += bodyRight
		yawTorque += c.ahead * bodyRight - c.right * bodyForward
	end

	-- World-frame velocity avoids the energy drift of integrating in the rotating body frame.
	v.vx += (forceForward * cos - forceRight * sin) / v.mass * dt
	v.vy += (forceForward * sin + forceRight * cos) / v.mass * dt
	v.yawRate += yawTorque / v.inertia[4] * dt
	v.heading += v.yawRate * dt
	v.x += v.vx * dt
	v.y += v.vy * dt
end

return table.freeze(PropertyVehicle)
