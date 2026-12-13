--!strict
-- Random tunes, perturbed from the shipped Default tune, and random solver inputs.

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local PacejkaTire = require("../src/PacejkaTire")
local Physics = require("../src")
local PropertyKit = require("./PropertyKit")

type Rng = PropertyKit.Rng

export type Tune = {
	weightKg: number,
	frontRatio: number,
	front: Physics.SuspensionCornerTune,
	rear: Physics.SuspensionCornerTune,
	tire: Physics.BasicTireTune,
	pacejka: Physics.PacejkaTireTune,
	steering: Physics.BasicSteeringTune,
	powertrain: Physics.BasicPowertrainTune,
	assists: Physics.AssistsTune,
	frontStaticCamberDeg: number,
	rearStaticCamberDeg: number,
	frontCamberGainDegPerM: number,
	rearCamberGainDegPerM: number,
	arbStiffnessNm: number,
}

local pick = PropertyKit.pick
local COMPOUNDS: { Physics.TireCompoundId } =
	{ "Street", "Sport", "SemiSlick", "Slick", "Drift", "OffRoad" }
local TRANS_MODES: { Physics.TransmissionMode } = { "Auto", "DCT", "Manual" }
-- Resolved from this module, so the suite runs from any working directory.
local MODULE_DIR = string.match(debug.info(1, "s"), "^(.*)[/\\]") or "."
local TUNES_DIR = MODULE_DIR .. "/../../core/src/Shared/Tunes/"

local function enumStub(): any
	return setmetatable({}, {
		__index = function(): any
			return enumStub()
		end,
	})
end

-- The shipped tunes require Roblox-only type modules, so load them with stubbed globals.
local function loadTune(fileName: string, modules: { [string]: any }): any
	local chunk = luau.load(fs.readFile(TUNES_DIR .. fileName), {
		debugName = TUNES_DIR .. fileName,
		environment = {
			Enum = enumStub(),
			require = function(path: string): any
				return modules[path] or {}
			end,
		},
	})
	return (chunk :: any)()
end

local DEFAULT_TUNE = loadTune("Default.luau", {
	["./DefaultPhysics"] = loadTune("DefaultPhysics.luau", {}),
})

-- `extreme` adds zeroed, 10x smaller and 10x larger fields on top of the +/-50 % spread.
local function perturb(rng: Rng, value: any, extreme: boolean): any
	if type(value) == "number" then
		local roll = rng:nextFloat()
		if extreme and roll < 0.15 then
			return value * (if roll < 0.05 then 0 elseif roll < 0.1 then 0.1 else 10)
		end
		return value * rng:nextRange(0.5, 1.5)
	elseif type(value) == "boolean" then
		return if PropertyKit.chance(rng, 0.2) then not value else value
	elseif type(value) ~= "table" then
		return value
	end
	local keys: { any } = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys)
	local copy: { [any]: any } = {}
	for _, key in keys do
		copy[key] = perturb(rng, value[key], extreme)
	end
	return copy
end

local PropertyGen = { defaultTune = DEFAULT_TUNE }

function PropertyGen.tune(rng: Rng, extreme: boolean): Tune
	local raw = perturb(rng, {
		weightKg = DEFAULT_TUNE.Weight,
		frontRatio = DEFAULT_TUNE.WeightDist / 100,
		sus = DEFAULT_TUNE.ShapecastSuspension,
		tire = DEFAULT_TUNE.BasicTire,
		steering = DEFAULT_TUNE.BasicSteering,
		powertrain = DEFAULT_TUNE.BasicPowertrain,
		simcade = DEFAULT_TUNE.Simcade,
	}, extreme)
	local sus, powertrain, pacejka = raw.sus, raw.powertrain, raw.simcade.pacejkaTire
	local arbCamber = raw.simcade.arbCamber

	-- Keep the orderings a valid tune must respect.
	local rpm = { powertrain.idleRpm, powertrain.peakTorqueRpm, powertrain.redlineRpm }
	table.sort(rpm)
	powertrain.idleRpm, powertrain.peakTorqueRpm, powertrain.redlineRpm = rpm[1], rpm[2], rpm[3]
	if powertrain.shiftDownRpm > powertrain.shiftUpRpm then
		powertrain.shiftDownRpm, powertrain.shiftUpRpm =
			powertrain.shiftUpRpm, powertrain.shiftDownRpm
	end
	if pacejka.minLoadGripScale > pacejka.maxLoadGripScale then
		pacejka.minLoadGripScale, pacejka.maxLoadGripScale =
			pacejka.maxLoadGripScale, pacejka.minLoadGripScale
	end
	powertrain.forcedInduction.inductionType =
		PropertyKit.oneOf(rng, { "None", "Turbo", "Supercharger" })

	local function corner(axle: string, restLengthMeters: number): Physics.SuspensionCornerTune
		return {
			naturalFrequencyHz = sus[axle .. "FrequencyHz"],
			dampingRatioBump = sus[axle .. "DampingBump"],
			dampingRatioRebound = sus[axle .. "DampingRebound"],
			restLengthMeters = restLengthMeters,
			bumpStopRatio = sus.BumpStopRatio,
			bumpStopStiffnessRatio = sus.BumpStopStiffnessRatio,
		}
	end

	return {
		weightKg = raw.weightKg,
		frontRatio = raw.frontRatio,
		front = corner("Front", sus.FrontRestLengthMeters),
		rear = corner("Rear", sus.RearRestLengthMeters),
		tire = raw.tire,
		pacejka = pacejka,
		steering = raw.steering,
		powertrain = powertrain,
		assists = raw.simcade.assists,
		frontStaticCamberDeg = arbCamber.frontStaticCamberDeg,
		rearStaticCamberDeg = arbCamber.rearStaticCamberDeg,
		frontCamberGainDegPerM = arbCamber.frontCamberGainDegPerM,
		rearCamberGainDegPerM = arbCamber.rearCamberGainDegPerM,
		arbStiffnessNm = arbCamber.frontArbStiffnessNm,
	}
end

function PropertyGen.surface(rng: Rng): Physics.ResolvedSurfaceGrip
	local name = PropertyKit.oneOf(
		rng,
		{ "Asphalt", "Concrete", "Gravel", "Dirt", "Grass", "Sand", "Mud", "Snow", "Ice", "Other" }
	)
	return Physics.SurfaceMap.resolve(
		name,
		pick(rng, 0, 1),
		COMPOUNDS[rng:nextU32() % #COMPOUNDS + 1]
	)
end

function PropertyGen.dt(rng: Rng): number
	return PropertyKit.oneOf(rng, { 0, 1 / 240, 1 / 60, 1 / 60, 1 / 20, 0.1, 1 })
end

function PropertyGen.tireInput(rng: Rng): Physics.TireCornerInput
	return {
		grounded = PropertyKit.chance(rng, 0.9),
		normalForceN = pick(rng, 0, 60000),
		cornerMassKg = pick(rng, 0, 1500),
		wheelRadiusMeters = if PropertyKit.chance(rng, 0.05) then 0 else pick(rng, 0.2, 0.6),
		vLongMs = pick(rng, -120, 120),
		vLatMs = pick(rng, -60, 60),
		driveTorqueNm = pick(rng, -12000, 12000),
		brakeTorqueNm = pick(rng, 0, 12000),
	}
end

-- Wheel speed is drawn independently of ground speed, so slip ratio covers its clamped range.
function PropertyGen.pacejkaInput(rng: Rng): PacejkaTire.PacejkaCornerInput
	local base = PropertyGen.tireInput(rng)
	local surface = PropertyGen.surface(rng)
	return {
		grounded = base.grounded,
		normalForceN = base.normalForceN,
		cornerMassKg = base.cornerMassKg,
		wheelRadiusMeters = base.wheelRadiusMeters,
		vLongMs = base.vLongMs,
		vLatMs = base.vLatMs,
		wheelOmegaRadSec = pick(rng, -250, 250),
		camberRad = pick(rng, -0.5, 0.5),
		surfaceGripScale = surface.gripScale,
		surfaceStiffnessScale = surface.stiffnessScale,
		surfaceRollingScale = surface.rollingScale,
		driveTorqueNm = base.driveTorqueNm,
		brakeTorqueNm = base.brakeTorqueNm,
	}
end

function PropertyGen.suspensionInput(rng: Rng, restLengthMeters: number): Physics.CornerInput
	return {
		grounded = PropertyKit.chance(rng, 0.9),
		hitDistanceMeters = pick(rng, -0.2, restLengthMeters + 0.2),
		compressionVelocityMs = pick(rng, -30, 30),
		surfaceNormalDotUp = pick(rng, -1, 1),
	}
end

function PropertyGen.powertrainInput(rng: Rng): Physics.PowertrainInput
	return {
		rawThrottle = pick(rng, 0, 1),
		rawBrake = pick(rng, 0, 1),
		forwardSpeedMs = pick(rng, -120, 120),
		driveWheelAvgRadSec = pick(rng, -250, 250),
		autoMode = PropertyKit.chance(rng, 0.5),
		pBrake = PropertyKit.chance(rng, 0.2),
		clutchHeld = PropertyKit.chance(rng, 0.2),
		shiftUpQueued = PropertyKit.chance(rng, 0.2),
		shiftDownQueued = PropertyKit.chance(rng, 0.2),
		isOn = PropertyKit.chance(rng, 0.9),
		transMode = TRANS_MODES[rng:nextU32() % #TRANS_MODES + 1],
		torqueMultiplier = pick(rng, 0, 2),
		launchControlActive = PropertyKit.chance(rng, 0.3),
		launchRpm = pick(rng, 0, 12000),
	}
end

function PropertyGen.assistsInput(rng: Rng): Physics.AssistsInput
	local speed = pick(rng, 0, 120)
	local input: Physics.AssistsInput = {
		speedMs = speed,
		forwardSpeedMs = speed * pick(rng, -1, 1),
		yawRateRadSec = pick(rng, -6, 6),
		steerAngleRad = pick(rng, -0.8, 0.8),
		wheelbaseMeters = pick(rng, 0, 4),
		throttleInput = pick(rng, 0, 1),
		brakeInput = pick(rng, 0, 1),
		gear = PropertyKit.oneOf(rng, { -1, 0, 1, 2, 6 }),
		cornerCount = 4,
		cornerGrounded = {},
		cornerIsFront = { true, true, false, false },
		cornerIsLeft = { true, false, true, false },
		cornerDriven = {},
		cornerSlipRatio = {},
	}
	for i = 1, 4 do
		input.cornerGrounded[i] = PropertyKit.chance(rng, 0.8)
		input.cornerDriven[i] = PropertyKit.chance(rng, 0.6)
		input.cornerSlipRatio[i] = pick(rng, -3, 3)
	end
	return input
end

return table.freeze(PropertyGen)
