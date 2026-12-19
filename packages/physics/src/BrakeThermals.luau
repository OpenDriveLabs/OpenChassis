--!strict
--!native
--!optimize 2

-- Pure SI brake rotor thermodynamics, thermal fade, EBD dynamic bias, and handbrake solver.
-- References: docs/research/08-brakes-and-electronics/01-brakes-abs-tcs-esc.md
-- (Gillespie ch. 3; Limpert, Brake Design and Safety).

export type RotorThermalTune = {
	rotorMassKg: number,
	specificHeatJKgK: number,
	rotorAreaM2: number,
	heatPartition: number,
	baseConvectionWm2K: number,
	velocityConvectionCoeff: number,
	emissivity: number,
	coldRefTempC: number,
	coldBiteScale: number,
	optimalMinC: number,
	optimalMaxC: number,
	fadeFullC: number,
	minFadeScale: number,
	glowStartC: number,
	glowMaxC: number,
	maxTempC: number,
}

export type RotorThermalState = { temperatureC: number }

export type RotorStepInput = {
	commandedTorqueNm: number,
	wheelOmegaRadSec: number,
	vehicleSpeedMs: number,
	ambientTempC: number?,
}

export type RotorStepOutput = {
	temperatureC: number,
	fadeScale: number,
	effectiveTorqueNm: number,
	heatInputW: number,
	coolingPowerW: number,
	glowIntensity: number,
	isFading: boolean,
}

export type EbdBrakeTune = {
	wheelbaseM: number,
	cgToRearAxleM: number,
	cgHeightM: number,
	staticFrontBias: number,
	ebdAuthority: number,
	minFrontBias: number,
	maxFrontBias: number,
	maxServiceBrakeTorqueNm: number,
	maxHandbrakeTorqueNm: number,
	handbrakeThermalFadeShare: number,
}

export type AxleBrakeInput = {
	brakePedal: number,
	handbrakeInput: number,
	brakingDecelMs2: number,
	frontFadeScale: number,
	rearFadeScale: number,
}

export type AxleBrakeOutput = {
	frontBias: number,
	rearBias: number,
	frontWheelTorqueNm: number,
	rearWheelTorqueNm: number,
	handbrakeWheelTorqueNm: number,
	rearAbsAllowed: boolean,
}

local GRAVITY_MS2 = 9.80665
local STEFAN_BOLTZMANN = 5.670374419e-8
local KELVIN_OFFSET = 273.15
local DEFAULT_AMBIENT_C = 20.0
local MIN_TEMP_C = -50.0
local MAX_EXP_ARG = 50.0
local EPSILON = 1e-9

local function makeRotor(
	m: number,
	cp: number,
	area: number,
	h0: number,
	hv: number,
	em: number,
	cold: number,
	oMin: number,
	oMax: number,
	fFull: number,
	fMin: number,
	tMax: number
): RotorThermalTune
	local glowStart = math.max(600.0, oMax - 250.0)
	return table.freeze({
		rotorMassKg = m,
		specificHeatJKgK = cp,
		rotorAreaM2 = area,
		heatPartition = 0.88,
		baseConvectionWm2K = h0,
		velocityConvectionCoeff = hv,
		emissivity = em,
		coldRefTempC = 20.0,
		coldBiteScale = cold,
		optimalMinC = oMin,
		optimalMaxC = oMax,
		fadeFullC = fFull,
		minFadeScale = fMin,
		glowStartC = glowStart,
		glowMaxC = glowStart + 350.0,
		maxTempC = tMax,
	})
end

-- Ventilated rotor effective area (both friction faces + internal cooling vanes).
local PRESETS: { [string]: RotorThermalTune } = table.freeze({
	Street = makeRotor(7.5, 460, 0.24, 15, 6.5, 0.55, 0.90, 70, 500, 800, 0.35, 1200),
	Sport = makeRotor(9.5, 460, 0.30, 18, 7.5, 0.60, 0.80, 120, 650, 920, 0.45, 1300),
	CarbonCeramic = makeRotor(5.5, 800, 0.32, 20, 8.0, 0.75, 0.65, 250, 900, 1250, 0.60, 1500),
})

local EBD_SEDAN_PRESET: EbdBrakeTune = table.freeze({
	wheelbaseM = 2.70,
	cgToRearAxleM = 1.50,
	cgHeightM = 0.55,
	staticFrontBias = 0.65,
	ebdAuthority = 1.0,
	minFrontBias = 0.55,
	maxFrontBias = 0.85,
	maxServiceBrakeTorqueNm = 4860.0,
	maxHandbrakeTorqueNm = 3200.0,
	handbrakeThermalFadeShare = 0.25,
})

local BrakeThermals = {}
BrakeThermals.PRESETS = PRESETS
BrakeThermals.EBD_SEDAN_PRESET = EBD_SEDAN_PRESET

local function finiteOr(value: number, fallback: number): number
	return if value - value == 0 then value else fallback
end

local function clampAmbient(ambientTempC: number?): number
	local raw = if ambientTempC ~= nil then ambientTempC else DEFAULT_AMBIENT_C
	return math.clamp(finiteOr(raw, DEFAULT_AMBIENT_C), MIN_TEMP_C, 200.0)
end

local function smoothstep01(u: number): number
	local c = math.clamp(u, 0, 1)
	return c * c * (3 - 2 * c)
end

function BrakeThermals.createRotorState(ambientTempC: number?): RotorThermalState
	return { temperatureC = clampAmbient(ambientTempC) }
end

function BrakeThermals.resetRotorState(state: RotorThermalState, ambientTempC: number?)
	state.temperatureC = clampAmbient(ambientTempC)
end

function BrakeThermals.createRotorOutput(): RotorStepOutput
	return {
		temperatureC = DEFAULT_AMBIENT_C,
		fadeScale = 1,
		effectiveTorqueNm = 0,
		heatInputW = 0,
		coolingPowerW = 0,
		glowIntensity = 0,
		isFading = false,
	}
end

function BrakeThermals.createAxleOutput(): AxleBrakeOutput
	return {
		frontBias = 0.65,
		rearBias = 0.35,
		frontWheelTorqueNm = 0,
		rearWheelTorqueNm = 0,
		handbrakeWheelTorqueNm = 0,
		rearAbsAllowed = true,
	}
end

-- Pad friction scale across cold bite -> optimal window -> thermal fade.
function BrakeThermals.computeFadeMultiplier(tune: RotorThermalTune, temperatureC: number): number
	local temp, coldRef = finiteOr(temperatureC, DEFAULT_AMBIENT_C), finiteOr(tune.coldRefTempC, 20)
	local optMin = math.max(finiteOr(tune.optimalMinC, 70), coldRef + 1)
	local optMax = math.max(finiteOr(tune.optimalMaxC, 500), optMin + 1)
	local fadeFull = math.max(finiteOr(tune.fadeFullC, 800), optMax + 1)
	local coldBite = math.clamp(finiteOr(tune.coldBiteScale, 0.9), 0.1, 1.0)
	local minFade = math.clamp(finiteOr(tune.minFadeScale, 0.35), 0.05, 1.0)
	if temp < optMin then
		return coldBite + (1 - coldBite) * smoothstep01((temp - coldRef) / (optMin - coldRef))
	elseif temp <= optMax then
		return 1.0
	end
	return 1.0 - (1.0 - minFade) * smoothstep01((temp - optMax) / (fadeFull - optMax))
end

-- Ideal front brake bias under longitudinal load transfer: (b + h * a_x / g) / L.
function BrakeThermals.computeEbdFrontBias(tune: EbdBrakeTune, brakingDecelMs2: number): number
	local minBias = math.clamp(finiteOr(tune.minFrontBias, 0.5), 0, 1)
	local maxBias = math.clamp(finiteOr(tune.maxFrontBias, 0.85), minBias, 1)
	local staticBias = math.clamp(finiteOr(tune.staticFrontBias, 0.65), minBias, maxBias)
	local authority = math.clamp(finiteOr(tune.ebdAuthority, 1), 0, 1)
	local wheelbase = math.max(finiteOr(tune.wheelbaseM, 2.7), 0.5)
	local b = math.clamp(finiteOr(tune.cgToRearAxleM, 1.5), 0, wheelbase)
	local h = math.max(finiteOr(tune.cgHeightM, 0.55), 0)
	local decelG = math.max(finiteOr(brakingDecelMs2, 0), 0) / GRAVITY_MS2
	local raw = staticBias + authority * ((b + h * decelG) / wheelbase - staticBias)
	return math.clamp(raw, minBias, maxBias)
end

-- Zero-allocation rotor thermal integrator (exact exponential step with linearized T^4 radiation).
function BrakeThermals.stepRotorInto(
	state: RotorThermalState,
	tune: RotorThermalTune,
	input: RotorStepInput,
	dt: number,
	out: RotorStepOutput
)
	local ambient = clampAmbient(input.ambientTempC)
	local maxTemp = math.max(finiteOr(tune.maxTempC, 1200), ambient + 50)
	local temp = math.clamp(finiteOr(state.temperatureC, ambient), MIN_TEMP_C, maxTemp)

	local fadeBefore = BrakeThermals.computeFadeMultiplier(tune, temp)
	local cmdTorque = math.max(finiteOr(input.commandedTorqueNm, 0), 0)
	local omega = math.abs(finiteOr(input.wheelOmegaRadSec, 0))
	local speed = math.abs(finiteOr(input.vehicleSpeedMs, 0))
	local part = math.clamp(finiteOr(tune.heatPartition, 0.88), 0, 1)
	local heatInputW = part * (cmdTorque * fadeBefore) * omega
	local area = math.max(finiteOr(tune.rotorAreaM2, 0.24), 0)
	local hBase = math.max(finiteOr(tune.baseConvectionWm2K, 15), 0)
	local hVel = math.max(finiteOr(tune.velocityConvectionCoeff, 6.5), 0)
	local hEff = hBase + hVel * (speed ^ 0.8)
	local emis = math.clamp(finiteOr(tune.emissivity, 0.55), 0, 1)

	local tK, ambK = temp + KELVIN_OFFSET, ambient + KELVIN_OFFSET
	local kRad = emis * STEFAN_BOLTZMANN * area * (tK + ambK) * (tK * tK + ambK * ambK)
	local kTotal = hEff * area + kRad
	local coolingPowerW = kTotal * (temp - ambient)

	local safeDt = finiteOr(dt, 0)
	local mass = math.max(finiteOr(tune.rotorMassKg, 7.5), 0.1)
	local heatCap = mass * math.max(finiteOr(tune.specificHeatJKgK, 460), 10)
	local nextTemp = temp
	if safeDt > 0 then
		if kTotal > EPSILON then
			local alpha = 1 - math.exp(-math.clamp((kTotal / heatCap) * safeDt, 0, MAX_EXP_ARG))
			nextTemp = temp + (ambient + heatInputW / kTotal - temp) * alpha
		else
			nextTemp = temp + (heatInputW / heatCap) * safeDt
		end
	end
	nextTemp = math.clamp(nextTemp, MIN_TEMP_C, maxTemp)
	state.temperatureC = nextTemp

	local fadeAfter = BrakeThermals.computeFadeMultiplier(tune, nextTemp)
	local glowStart = finiteOr(tune.glowStartC, 600)
	local glowSpan = math.max(finiteOr(tune.glowMaxC, 950) - glowStart, 1)
	out.temperatureC, out.fadeScale, out.effectiveTorqueNm =
		nextTemp, fadeAfter, cmdTorque * fadeAfter
	out.heatInputW, out.coolingPowerW = heatInputW, coolingPowerW
	out.glowIntensity = math.clamp((nextTemp - glowStart) / glowSpan, 0, 1)
	out.isFading = nextTemp > finiteOr(tune.optimalMaxC, 500)
end

-- Zero-allocation EBD axle torque allocator with rear-only handbrake lock and ABS lockout flag.
function BrakeThermals.solveAxleBrakesInto(
	tune: EbdBrakeTune,
	input: AxleBrakeInput,
	out: AxleBrakeOutput
)
	local pedal = math.clamp(finiteOr(input.brakePedal, 0), 0, 1)
	local hb = math.clamp(finiteOr(input.handbrakeInput, 0), 0, 1)
	local fFade = math.clamp(finiteOr(input.frontFadeScale, 1), 0, 1)
	local rFade = math.clamp(finiteOr(input.rearFadeScale, 1), 0, 1)
	local fBias = BrakeThermals.computeEbdFrontBias(tune, input.brakingDecelMs2)
	local svc = pedal * math.max(finiteOr(tune.maxServiceBrakeTorqueNm, 0), 0)
	local hbMax = math.max(finiteOr(tune.maxHandbrakeTorqueNm, 0), 0)
	local hbShare = math.clamp(finiteOr(tune.handbrakeThermalFadeShare, 0.25), 0, 1)
	local hbWheel = 0.5 * hb * hbMax * (1 - hbShare * (1 - rFade))

	out.frontBias, out.rearBias = fBias, 1 - fBias
	out.frontWheelTorqueNm = 0.5 * svc * fBias * fFade
	out.rearWheelTorqueNm = 0.5 * svc * (1 - fBias) * rFade + hbWheel
	out.handbrakeWheelTorqueNm = hbWheel
	out.rearAbsAllowed = hb <= 0.05
end

return table.freeze(BrakeThermals)
