--!strict
-- Property-based invariants of the physics solvers: finite outputs and hard limits. Vehicle-level
-- properties live in PropertyDynamics.

local Harness = require("./Harness")
local Physics = require("../src")
local PropertyDynamics = require("./PropertyDynamics")
local PropertyGen = require("./PropertyGen")
local PropertyKit = require("./PropertyKit")

local Assists = Physics.Assists
local PacejkaTire, Powertrain = Physics.PacejkaTire, Physics.Powertrain
local Steering, Suspension, Tire = Physics.Steering, Physics.Suspension, Physics.Tire

type Rng = PropertyKit.Rng

local forAll, pick = PropertyKit.forAll, PropertyKit.pick
local finite = PropertyKit.assertAllFinite

local function tireCase(rng: Rng)
	return {
		tune = PropertyGen.tune(rng, true),
		input = PropertyGen.tireInput(rng),
		dt = PropertyGen.dt(rng),
	}
end

local function pacejkaCase(rng: Rng)
	return {
		tune = PropertyGen.tune(rng, true),
		input = PropertyGen.pacejkaInput(rng),
		dt = PropertyGen.dt(rng),
	}
end

local function suspensionCase(rng: Rng)
	local tune = PropertyGen.tune(rng, true)
	return {
		tune = tune,
		massKg = pick(rng, 0, 5000),
		input = PropertyGen.suspensionInput(rng, tune.front.restLengthMeters),
		dt = PropertyGen.dt(rng),
	}
end

local function solveSuspension(case: any): Physics.CornerOutput
	local calibration = Suspension.calibrateCorner(case.massKg, case.tune.front)
	finite(calibration, "calibration")
	return Suspension.solveCorner(calibration, case.tune.front, case.input, case.dt)
end

-- A stateful run with changing inputs and timesteps, including 0 and 1 s spikes.
local function powertrainCase(rng: Rng)
	local frames = {}
	for i = 1, 30 do
		frames[i] = { input = PropertyGen.powertrainInput(rng), dt = PropertyGen.dt(rng) }
	end
	return { tune = PropertyGen.tune(rng, true), frames = frames }
end

local function register()
	forAll("Tire outputs are finite", 0x71BE, tireCase, function(case)
		finite(Tire.solveCorner(case.tune.tire, case.input, case.dt), "tire")
	end)

	forAll("PacejkaTire outputs and wheel speed are finite", 0xACE7, pacejkaCase, function(case)
		local input = table.clone(case.input)
		for _ = 1, 10 do
			local out = PacejkaTire.solveCorner(case.tune.pacejka, input, case.dt)
			finite(out, "pacejka")
			input.wheelOmegaRadSec = out.wheelOmegaNextRadSec
		end
	end)

	forAll("Suspension outputs are finite", 0x5052, suspensionCase, function(case)
		finite(solveSuspension(case), "suspension")
		local compression = case.input.hitDistanceMeters
		finite(
			Suspension.computeArbForceN(compression, -compression, case.tune.arbStiffnessNm),
			"arb"
		)
		finite(
			Suspension.computeDynamicCamberRad(
				case.tune.frontStaticCamberDeg,
				case.tune.frontCamberGainDegPerM,
				compression,
				case.tune.front.restLengthMeters,
				true
			),
			"camber"
		)
		finite(
			{ Suspension.computeCornerMasses(case.massKg, case.tune.frontRatio, 2, 2) },
			"corner masses"
		)
	end)

	forAll("Powertrain state and outputs are finite", 0x9077, powertrainCase, function(case)
		local tune = case.tune.powertrain
		local state = Powertrain.createState(tune)
		for _, frame in case.frames do
			finite(Powertrain.step(state, tune, frame.input, frame.dt), "powertrain")
			finite(state, "powertrain state")
		end
	end)

	forAll("Steering outputs are finite", 0x57EE, function(rng: Rng)
		return {
			tune = PropertyGen.tune(rng, true),
			current = pick(rng, -1.5, 1.5),
			target = pick(rng, -1.5, 1.5),
			speedMs = pick(rng, -120, 120),
			wheelbaseMeters = pick(rng, 0, 4),
			trackMeters = pick(rng, 0, 2.5),
			dt = PropertyGen.dt(rng),
		}
	end, function(case)
		local tune = case.tune.steering
		local axis = Steering.stepSteerInput(case.current, case.target, case.speedMs, tune, case.dt)
		local center = axis * Steering.computeMaxSteerRad(tune, case.speedMs)
		finite({ axis, center }, "steering")
		finite({
			Steering.computeAckermannAngles(
				center,
				case.wheelbaseMeters,
				case.trackMeters,
				tune.ackermannFactor
			),
		}, "ackermann")
	end)

	forAll("Assists outputs are finite", 0xA551, function(rng: Rng)
		return { tune = PropertyGen.tune(rng, true), input = PropertyGen.assistsInput(rng) }
	end, function(case)
		local out = Assists.createOutput(4)
		Assists.evaluateInto(case.tune.assists, case.input, out)
		finite(out, "assists")
	end)

	forAll("Tire force stays within mu * Fz", 0x3C1F, tireCase, function(case)
		local out = Tire.solveCorner(case.tune.tire, case.input, case.dt)
		local limit = math.max(case.tune.tire.gripMu, 0) * math.max(case.input.normalForceN, 0)
		local force = math.sqrt(out.fxN * out.fxN + out.fyN * out.fyN)
		Harness.assertTrue(force <= limit * (1 + 1e-9) + 1e-5, "tire force within mu * Fz")
	end)

	forAll("PacejkaTire force stays within mu * Fz", 0x3C2F, pacejkaCase, function(case)
		local out = PacejkaTire.solveCorner(case.tune.pacejka, case.input, case.dt)
		local limit = out.effectiveMu * math.max(case.input.normalForceN, 0)
		local force = math.sqrt(out.fxN * out.fxN + out.fyN * out.fyN)
		Harness.assertTrue(force <= limit * (1 + 1e-9) + 1e-5, "tire force within mu * Fz")
	end)

	forAll("A sliding locked wheel never pushes along its slip", 0x10C4, function(rng: Rng)
		local case = pacejkaCase(rng)
		local input = case.input
		local rolling = math.max(case.tune.pacejka.lowSpeedThresholdMs, 0.2) + pick(rng, 0, 100)
		input.vLongMs = if PropertyKit.chance(rng, 0.5) then rolling else -rolling
		input.wheelOmegaRadSec, input.camberRad, input.driveTorqueNm = 0, 0, 0
		return case
	end, function(case)
		local input = case.input
		local out = PacejkaTire.solveCorner(case.tune.pacejka, input, case.dt)
		Harness.assertTrue(out.fxN * input.vLongMs <= 1e-9, "Fx opposes the slide")
		Harness.assertTrue(out.fyN * input.vLatMs <= 1e-9, "Fy opposes the slide")
	end)

	forAll("A wheel off the ground produces no force", 0x0FF6, function(rng: Rng)
		local suspension = suspensionCase(rng)
		suspension.input.grounded = false
		local tire = pacejkaCase(rng)
		tire.input.grounded = false
		return { suspension = suspension, tire = tire }
	end, function(case)
		local out = solveSuspension(case.suspension)
		Harness.assertEqual(out.normalForceN, 0, "suspension force")
		Harness.assertEqual(out.springForceN, 0, "spring force")
		Harness.assertEqual(out.damperForceN, 0, "damper force")
		Harness.assertEqual(out.bumpStopForceN, 0, "bump stop force")
		local tire = case.tire
		local pacejka = PacejkaTire.solveCorner(tire.tune.pacejka, tire.input, tire.dt)
		local basic = Tire.solveCorner(tire.tune.tire, tire.input, tire.dt)
		Harness.assertEqual(math.abs(pacejka.fxN) + math.abs(pacejka.fyN), 0, "Pacejka force")
		Harness.assertEqual(math.abs(basic.fxN) + math.abs(basic.fyN), 0, "tire force")
	end)

	PropertyDynamics.register()
end

return table.freeze({
	register = register,
})
