--!strict

-- Frame-rate independence of the grounded tire (docs/specs/tire-wheel-coupling.md §5.1).

local Physics = require("../src")
local TireContact = require("../src/TireContact")

local PacejkaTire = Physics.PacejkaTire

local TUNE: Physics.PacejkaTireTune = {
	pacejkaB = 11,
	pacejkaC = 1.65,
	pacejkaD = 1.18,
	pacejkaE = 0.55,
	baseGripScale = 1.0,
	optimalSlipRatio = 0.12,
	optimalSlipAngleRad = 0.14,
	referenceLoadN = 3530,
	loadSensitivity = 0.18,
	minLoadGripScale = 0.68,
	maxLoadGripScale = 1.18,
	camberThrustCoeff = 0.25,
	camberGripLoss = 1.2,
	wheelInertiaKgm2 = 1.4,
	spinDampingNms = 0.25,
	rollingResistanceCoeff = 0.015,
	lowSpeedThresholdMs = 2.0,
	lowSpeedLatDampingRate = 14.0,
	restLongDampingRate = 10.0,
}

local MASS_KG = 360
local RADIUS_M = 0.32
local LOAD_N = 3530
local RATES = { 20, 60, 120, 240 }
local DIRECTIONS = { 1, -1 }
local SURFACE = Physics.SurfaceMap.resolve("Concrete", 0, "Sport")

local function input(
	vLong: number,
	omega: number,
	drive: number,
	brake: number
): Physics.PacejkaCornerInput
	return {
		grounded = true,
		normalForceN = LOAD_N,
		cornerMassKg = MASS_KG,
		wheelRadiusMeters = RADIUS_M,
		vLongMs = vLong,
		vLatMs = 0,
		wheelOmegaRadSec = omega,
		camberRad = 0,
		surfaceGripScale = SURFACE.gripScale,
		surfaceStiffnessScale = SURFACE.stiffnessScale,
		surfaceRollingScale = SURFACE.rollingScale,
		driveTorqueNm = drive,
		brakeTorqueNm = brake,
	}
end

-- Drives one corner from a rolling start and returns its speed after `seconds`, in m/s.
local function run(
	startMs: number,
	drive: number,
	brake: number,
	hz: number,
	seconds: number,
	slopeMs2: number?
): number
	local v = startMs
	local omega = v / RADIUS_M
	local accel = slopeMs2 or 0
	local dt = 1 / hz
	for _ = 1, math.floor(seconds * hz + 0.5) do
		local step = input(v, omega, drive, brake)
		step.externalAccelLongMs2 = accel
		local out = PacejkaTire.solveCorner(TUNE, step, dt)
		omega = out.wheelOmegaNextRadSec
		v += (out.fxN / MASS_KG + accel) * dt
	end
	return v
end

local function energy(v: number, omega: number): number
	return 0.5 * MASS_KG * v * v + 0.5 * TUNE.wheelInertiaKgm2 * omega * omega
end

-- Front corner from #65. Gravity acts on the body after the tire returns its force.
local function gradeInput(direction: number, brake: number): Physics.PacejkaCornerInput
	local step = input(0, 0, 0, brake)
	local grade = math.rad(15)
	step.cornerMassKg = 316.8
	step.wheelRadiusMeters = 0.34
	step.normalForceN = step.cornerMassKg * 9.8 * math.cos(grade)
	step.externalAccelLongMs2 = direction * 9.8 * math.sin(grade)
	return step
end

local TireRateTests = {}

function TireRateTests.register(Harness: any)
	-- name, start km/h, drive, brake, seconds, expected km/h
	local CASES = {
		{ "coast", 6, 0, 0, 3, 4.292 },
		{ "low-speed coast", 2, 0, 0, 3, 0.028 },
		{ "engine braking 5.4", 6, 0, 5.4, 3, 3.81 },
		{ "engine braking 20", 6, 0, 20, 3, 2.509 },
		{ "brake 400", 30, 0, 400, 3, 0 },
		{ "lockup", 50, 0, 1885, 1, 18.83 },
		{ "drive 150", 30, 150, 0, 3, 41.231 },
		{ "wheelspin", 20, 2000, 0, 3, 93.82 },
		{ "drive near the slip peak", 7.2, 1330, 0, 0.5, 26.79 },
		{ "brake near lockup", 7.2, 0, 1200, 0.5, 0 },
		{ "launch near breakaway", 0, 1220, 0, 0.5, 18.037 },
	}

	Harness.test("TireRate: same speed at 20 / 60 / 120 / 240 Hz", function()
		for _, case in CASES do
			local name, kmh, drive = case[1] :: string, case[2] :: number, case[3] :: number
			local brake, seconds = case[4] :: number, case[5] :: number
			local expected = case[6] :: number
			for _, direction in DIRECTIONS do
				local low, high = math.huge, -math.huge
				for _, hz in RATES do
					local start = Physics.Units.kmhToMs(kmh) * direction
					local v = run(start, drive * direction, brake, hz, seconds)
					local result = Physics.Units.msToKmh(v) * direction
					Harness.assertNear(result, expected, 0.06, `{name} at {hz} Hz`)
					low, high = math.min(low, result), math.max(high, result)
				end
				Harness.assertTrue(high - low <= 0.1, `{name} spread {high - low} km/h`)
			end
		end
	end)

	Harness.test("TireRate: a spinning-up wheel near breakaway stays rate independent", function()
		for _, direction in DIRECTIONS do
			for _, hz in RATES do
				local v, omega = 1.5 * direction, 5.625 * direction
				for _ = 1, hz / 2 do
					local step = input(v, omega, 1357 * direction, 0)
					local out = PacejkaTire.solveCorner(TUNE, step, 1 / hz)
					omega = out.wheelOmegaNextRadSec
					v += out.fxN / MASS_KG / hz
				end
				local kmh = Physics.Units.msToKmh(v) * direction
				Harness.assertNear(kmh, 25.423, 0.06, `breakaway at {hz} Hz`)
			end
		end
	end)

	Harness.test("TireRate: a car released on a slope creeps alike at every rate", function()
		for _, direction in DIRECTIONS do
			for _, hz in RATES do
				local out = run(0, 0, 0, hz, 2, 2 * direction)
				Harness.assertNear(
					Physics.Units.msToKmh(out) * direction,
					0.781,
					0.05,
					`slope {hz} Hz`
				)
			end
		end
	end)

	Harness.test("TireRate: the service brake holds a 15 degree grade for three seconds", function()
		for _, direction in DIRECTIONS do
			for _, hz in RATES do
				local step = gradeInput(direction, 1885)
				local accel = step.externalAccelLongMs2 :: number
				local drift = 0
				for _ = 1, 3 * hz do
					local out = PacejkaTire.solveCorner(TUNE, step, 1 / hz)
					step.wheelOmegaRadSec = out.wheelOmegaNextRadSec
					step.vLongMs += (out.fxN / step.cornerMassKg + accel) / hz
					drift += math.abs(step.vLongMs) / hz
					Harness.assertEqual(step.wheelOmegaRadSec, 0, `held wheel at {hz} Hz`)
				end
				Harness.assertTrue(drift <= 0.05, `grade drift {drift} m at {hz} Hz`)
				Harness.assertNear(step.vLongMs, 0, 1e-9, `stationary at {hz} Hz`)

				-- A downhill perturbation also exercises the nonzero-speed stopping bound.
				step.vLongMs = direction * 0.01
				local out = PacejkaTire.solveCorner(TUNE, step, 1 / hz)
				local after = step.vLongMs + (out.fxN / step.cornerMassKg + accel) / hz
				Harness.assertTrue(direction * after >= 0 and math.abs(after) < 0.01, "slows")
			end
		end
	end)

	Harness.test("TireRate: grade hold needs enough brake torque and grip", function()
		for _, direction in DIRECTIONS do
			for _, hz in RATES do
				local weak = gradeInput(direction, 100)
				local out = PacejkaTire.solveCorner(TUNE, weak, 1 / hz)
				local accel = weak.externalAccelLongMs2 :: number
				local after = (out.fxN / weak.cornerMassKg + accel) / hz
				Harness.assertTrue(direction * after > 0, `weak brake rolls at {hz} Hz`)
				if hz == 240 then
					-- One substep from rest, before rolling resistance contributes.
					local limit = weak.brakeTorqueNm / weak.wheelRadiusMeters
					Harness.assertNear(-direction * out.fxN, limit, 1e-6, "brake torque limit")
				end
				local slick = gradeInput(direction, 1885)
				slick.surfaceGripScale = 0.05
				out = PacejkaTire.solveCorner(TUNE, slick, 1 / hz)
				local grip = out.effectiveMu * slick.normalForceN
				Harness.assertNear(-direction * out.fxN, grip, 1e-6, "friction limit")
			end
		end
	end)

	Harness.test("TireRate: braking never reverses travel and a held wheel stays held", function()
		for _, hz in RATES do
			for _, direction in DIRECTIONS do
				for _, speed in { 0.1, 0.5 } do
					for _, drive in { 0, 0.1 } do
						local v = speed * direction
						local out = PacejkaTire.solveCorner(
							TUNE,
							input(v, v / RADIUS_M, drive * direction, 1885),
							1 / hz
						)
						local after = v + out.fxN / MASS_KG / hz
						Harness.assertTrue(after * direction >= -1e-9, `reversed at {hz} Hz`)
					end
				end
				local held = PacejkaTire.solveCorner(TUNE, input(direction, 0, 0, 1885), 1 / hz)
				Harness.assertEqual(held.wheelOmegaNextRadSec, 0, `held wheel at {hz} Hz`)
				Harness.assertTrue(held.slipRatio * direction < 0, "held wheel slip opposes")
			end
		end
	end)

	Harness.test("TireRate: a passive wheel never gains energy", function()
		-- speed m/s, wheel rad/s, normal load N
		local CASES_E = { { 0.24, 0.75, 3530 }, { 0.25, 0.4, 400 }, { 0.8, 2.3, 100 } }
		for _, hz in RATES do
			for _, direction in DIRECTIONS do
				for _, case in CASES_E do
					local v, omega = case[1] * direction, case[2] * direction
					local step = input(v, omega, 0, 0)
					step.normalForceN = case[3]
					local out = PacejkaTire.solveCorner(TUNE, step, 1 / hz)
					local after = energy(v + out.fxN / MASS_KG / hz, out.wheelOmegaNextRadSec)
					Harness.assertTrue(after <= energy(v, omega) + 1e-9, `energy at {hz} Hz`)
				end
			end
		end
	end)

	Harness.test("TireRate: saturation keeps one force for wheel and chassis", function()
		local step = input(1, 1 / RADIUS_M, 0, 800)
		step.vLatMs = 1.2
		local out = PacejkaTire.solveCorner(TUNE, step, 1 / 60)
		local force = math.sqrt(out.fxN * out.fxN + out.fyN * out.fyN)
		Harness.assertTrue(out.gripUtilization > 1, "fixture saturates the circle")
		Harness.assertTrue(force <= out.effectiveMu * LOAD_N + 1e-6, "inside the circle")

		local fast = PacejkaTire.solveCorner(TUNE, input(0, 300, 0, 0), 1 / 60)
		Harness.assertTrue(math.abs(fast.wheelOmegaNextRadSec) <= 250, "wheel speed bound")

		local contact = TireContact.newContact()
		contact.radiusMeters = RADIUS_M
		contact.vLongMs, contact.slipDenomMs = 5, 5
		contact.optimalSlipRatio = TUNE.optimalSlipRatio
		contact.stiffnessB, contact.shapeC = TUNE.pacejkaB, TUNE.pacejkaC
		contact.peakD, contact.curveE = TUNE.pacejkaD, TUNE.pacejkaE
		contact.gripN, contact.longSlipWeight = 4000, 1
		contact.inertiaKgm2, contact.spinDampingNms = 1.4, 0.25
		for _, torques in { { 2000, 0 }, { 0, 800 } } do
			contact.driveTorqueNm, contact.brakeTorqueNm = torques[1], torques[2]
			local start = 5 / RADIUS_M
			local omega = TireContact.solveWheel(contact, start, 1 / 120)
			local balance =
				TireContact.residual(contact, start, omega, contact.brakeTorqueNm, 1 / 120)
			Harness.assertTrue(math.abs(balance) <= 1e-4, `unbalanced wheel {balance}`)
		end
	end)
end

return table.freeze(TireRateTests)
