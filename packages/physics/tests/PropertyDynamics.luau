--!strict
-- Vehicle-level properties: dt spikes, bounded energy and frame-rate independence.

local Harness = require("./Harness")
local Physics = require("../src")
local PropertyEnergy = require("./PropertyEnergy")
local PropertyGen = require("./PropertyGen")
local PropertyKit = require("./PropertyKit")
local PropertyVehicle = require("./PropertyVehicle")

local FixedTimestep = Physics.FixedTimestep

type Rng = PropertyKit.Rng

local forAll, pick = PropertyKit.forAll, PropertyKit.pick
local finite = PropertyKit.assertAllFinite

local STEP = Physics.DEFAULT_TIMESTEP.stepSeconds
local ENERGY_SECONDS = 10
local ENERGY_TOLERANCE_J = 1
local INVARIANCE_SECONDS = 3
-- Same tolerance as the 4-corner invariance test in SimcadePhysicsTests.
local INVARIANCE_TOLERANCE = 1e-5

local function scenario(rng: Rng, coasting: boolean): PropertyVehicle.Scenario
	local moving = coasting or PropertyKit.chance(rng, 0.5)
	return {
		tune = PropertyGen.tune(rng, false),
		surface = PropertyGen.surface(rng),
		heaveM = pick(rng, -0.08, 0.2),
		pitchRad = pick(rng, -0.05, 0.05),
		rollRad = pick(rng, -0.07, 0.07),
		forwardMs = if moving then pick(rng, -15, 60) else 0,
		lateralMs = if moving then pick(rng, -4, 4) else 0,
		yawRate = if moving then pick(rng, -1, 1) else 0,
		coastSteerRad = if moving then pick(rng, -0.4, 0.4) else 0,
		coastBrakeNm = if moving and PropertyKit.chance(rng, 0.3) then pick(rng, 0, 3000) else 0,
	}
end

local function checkEnergy(input: PropertyVehicle.Scenario)
	local vehicle = PropertyVehicle.create(input, STEP)
	local measure = PropertyEnergy.meter(vehicle, STEP)
	local initial = measure()
	local limit = initial + ENERGY_TOLERANCE_J

	local controls = { powered = false, throttle = 0, brake = 0, steer = 0 }
	for i = 1, ENERGY_SECONDS / STEP do
		PropertyVehicle.step(vehicle, STEP, controls)
		local energy = measure()
		Harness.assertFinite(energy, "energy")
		if energy > limit then
			error(
				string.format(
					"energy rose from %.2f J to %.2f J at t=%.3f s",
					initial,
					energy,
					i * STEP
				)
			)
		end
	end
end

local function invarianceCase(rng: Rng)
	local controls: { PropertyVehicle.Controls } = {}
	for i = 1, INVARIANCE_SECONDS * 2 do
		controls[i] = {
			powered = true,
			throttle = pick(rng, 0, 1),
			brake = if PropertyKit.chance(rng, 0.3) then pick(rng, 0, 1) else 0,
			steer = pick(rng, -1, 1),
		}
	end
	return { scenario = scenario(rng, false), controls = controls }
end

-- Controls follow simulation time (one entry per 0.5 s of steps), never the render frame.
local function simulateAtFps(input: any, fps: number): { number }
	local vehicle = PropertyVehicle.create(input.scenario, STEP)
	local clock = FixedTimestep.create()
	local stepsPerControl = 0.5 / STEP
	for _ = 1, INVARIANCE_SECONDS * fps do
		FixedTimestep.advance(clock, Physics.DEFAULT_TIMESTEP, 1 / fps, function(dt: number)
			local index = math.min(clock.totalSteps // stepsPerControl + 1, #input.controls)
			PropertyVehicle.step(vehicle, dt, input.controls[index])
		end)
	end
	local state = {
		clock.totalSteps,
		vehicle.x,
		vehicle.y,
		vehicle.vx,
		vehicle.vy,
		vehicle.heading,
		vehicle.yawRate,
		vehicle.q[1],
		vehicle.q[2],
		vehicle.q[3],
		vehicle.qDot[1],
		vehicle.qDot[2],
		vehicle.qDot[3],
		vehicle.powertrain.rpm,
	}
	for _, corner in vehicle.corners do
		table.insert(state, corner.omega)
	end
	return state
end

local function assertVehicleFinite(vehicle: PropertyVehicle.Vehicle, path: string)
	finite({ vehicle.x, vehicle.y, vehicle.vx, vehicle.vy, vehicle.yawRate }, path .. " body")
	finite(vehicle.q, path .. " attitude")
	finite(vehicle.qDot, path .. " attitude rates")
	-- Carried into the next integration step, so a bad value here would pass the final step.
	finite(vehicle.qAccel, path .. " attitude accelerations")
	finite(vehicle.heading, path .. " heading")
	finite(vehicle.powertrain, path .. " powertrain")
	for _, corner in vehicle.corners do
		finite({ corner.omega, corner.slip }, path .. " wheel")
	end
end

local function register()
	forAll("A dt of 0 or a 1 s spike keeps the vehicle finite", 0xD700, function(rng: Rng)
		local case = invarianceCase(rng)
		local steps: { number } = {}
		for i = 1, 20 do
			steps[i] = PropertyKit.oneOf(rng, { 0, 1, STEP, STEP })
		end
		return { scenario = case.scenario, controls = case.controls, steps = steps }
	end, function(case)
		-- One vehicle takes the raw dt, the other goes through the accumulator, so neither path
		-- can overwrite a non-finite value of the other before it is checked.
		local raw = PropertyVehicle.create(case.scenario, STEP)
		local accumulated = PropertyVehicle.create(case.scenario, STEP)
		local clock = FixedTimestep.create()
		for i, dt in case.steps do
			local controls = case.controls[(i - 1) % #case.controls + 1]
			PropertyVehicle.step(raw, dt, controls)
			assertVehicleFinite(raw, "raw dt")
			FixedTimestep.advance(clock, Physics.DEFAULT_TIMESTEP, dt, function(fixed: number)
				PropertyVehicle.step(accumulated, fixed, controls)
				assertVehicleFinite(accumulated, "substep")
			end)
			finite({ clock.accumulator, clock.alpha }, "clock")
		end
	end)

	forAll("A resting or coasting vehicle never gains energy", 0xE4E6, function(rng: Rng)
		return scenario(rng, PropertyKit.chance(rng, 0.7))
	end, checkEnergy)

	forAll("20 / 60 / 240 FPS end in the same state", 0xF950, invarianceCase, function(case)
		local reference = simulateAtFps(case, 60)
		-- assertNear only checks the actual value, and a NaN expected value would pass.
		finite(reference, "state at 60 FPS")
		for _, fps in { 20, 240 } do
			for i, value in simulateAtFps(case, fps) do
				Harness.assertNear(
					value,
					reference[i],
					INVARIANCE_TOLERANCE,
					string.format("state %d at %d FPS", i, fps)
				)
			end
		end
	end)
end

return table.freeze({
	register = register,
})
