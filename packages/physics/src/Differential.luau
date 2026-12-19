--!strict
--!native
--!optimize 2

-- Pure SI axle differential and AWD center torque-split solver.
-- Supports Open, Torsen, ClutchLSD (1-way / 1.5-way / 2-way), and Locked axles
-- plus static + viscous/active AWD center redistribution.
-- Reference: docs/research/07-powertrain/01-engine-transmission-differential.md (Milliken ch. 20).

export type DifferentialType = "Open" | "Torsen" | "ClutchLSD" | "Locked"

export type AxleDiffTune = {
	diffType: DifferentialType,
	torqueBiasRatio: number,
	powerLockRatio: number,
	coastLockRatio: number,
	preloadTorqueNm: number,
	viscousCoeffNms: number,
	maxLockTorqueNm: number,
	wheelInertiaKgm2: number,
}

export type AxleDiffInput = {
	inputTorqueNm: number,
	leftOmegaRadSec: number,
	rightOmegaRadSec: number,
	leftGrounded: boolean?,
	rightGrounded: boolean?,
}

export type AxleDiffOutput = {
	leftTorqueNm: number,
	rightTorqueNm: number,
	lockingTorqueNm: number,
	energyBudgetTorqueNm: number,
	isLocked: boolean,
	isPower: boolean,
}

export type CenterDiffTune = {
	staticFrontBias: number,
	minFrontBias: number,
	maxFrontBias: number,
	viscousCouplingNms: number,
	activeSlipGain: number,
	preloadTorqueNm: number,
	maxTransferTorqueNm: number,
	axleInertiaKgm2: number,
}

export type CenterDiffInput = {
	inputTorqueNm: number,
	frontAvgOmegaRadSec: number,
	rearAvgOmegaRadSec: number,
	frontSlipRatio: number?,
	rearSlipRatio: number?,
}

export type CenterDiffOutput = {
	frontTorqueNm: number,
	rearTorqueNm: number,
	couplingTorqueNm: number,
	dynamicFrontBias: number,
	energyBudgetTorqueNm: number,
}

local OMEGA_EPS = 1e-6
local POWER_OMEGA_EPS = 1e-3

local function makeAxlePreset(
	diffType: DifferentialType,
	tbr: number,
	powerLock: number,
	coastLock: number,
	preload: number,
	visc: number,
	maxLock: number
): AxleDiffTune
	return table.freeze({
		diffType = diffType,
		torqueBiasRatio = tbr,
		powerLockRatio = powerLock,
		coastLockRatio = coastLock,
		preloadTorqueNm = preload,
		viscousCoeffNms = visc,
		maxLockTorqueNm = maxLock,
		wheelInertiaKgm2 = 1.4,
	})
end

local function makeCenterPreset(
	staticBias: number,
	minBias: number,
	maxBias: number,
	visc: number,
	activeGain: number,
	preload: number,
	maxTransfer: number
): CenterDiffTune
	return table.freeze({
		staticFrontBias = staticBias,
		minFrontBias = minBias,
		maxFrontBias = maxBias,
		viscousCouplingNms = visc,
		activeSlipGain = activeGain,
		preloadTorqueNm = preload,
		maxTransferTorqueNm = maxTransfer,
		axleInertiaKgm2 = 2.8,
	})
end

local PRESETS: { [string]: AxleDiffTune } = table.freeze({
	Open = makeAxlePreset("Open", 1.0, 0.0, 0.0, 0.0, 0.0, 0.0),
	Torsen = makeAxlePreset("Torsen", 3.0, 0.0, 0.0, 0.0, 0.0, 4000.0),
	ClutchLSD1Way = makeAxlePreset("ClutchLSD", 1.0, 0.60, 0.0, 60.0, 2.0, 4500.0),
	ClutchLSD15Way = makeAxlePreset("ClutchLSD", 1.0, 0.65, 0.30, 75.0, 2.5, 5000.0),
	ClutchLSD2Way = makeAxlePreset("ClutchLSD", 1.0, 0.75, 0.75, 95.0, 3.0, 5500.0),
	Locked = makeAxlePreset("Locked", 1.0, 1.0, 1.0, 0.0, 0.0, 20000.0),
})

local CENTER_PRESETS: { [string]: CenterDiffTune } = table.freeze({
	RWD = makeCenterPreset(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
	FWD = makeCenterPreset(1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0),
	AWDSport = makeCenterPreset(0.40, 0.25, 0.65, 18.0, 0.60, 50.0, 4000.0),
	AWDOnDemand = makeCenterPreset(0.90, 0.50, 0.95, 12.0, 0.85, 20.0, 3500.0),
})

local Differential = {}
Differential.PRESETS = PRESETS
Differential.CENTER_PRESETS = CENTER_PRESETS

local function finiteOr(value: number, fallback: number): number
	if value - value ~= 0 then
		return fallback
	end
	return value
end

function Differential.createAxleOutput(): AxleDiffOutput
	return {
		leftTorqueNm = 0,
		rightTorqueNm = 0,
		lockingTorqueNm = 0,
		energyBudgetTorqueNm = 0,
		isLocked = false,
		isPower = true,
	}
end

function Differential.createCenterOutput(): CenterDiffOutput
	return {
		frontTorqueNm = 0,
		rearTorqueNm = 0,
		couplingTorqueNm = 0,
		dynamicFrontBias = 0.5,
		energyBudgetTorqueNm = 0,
	}
end

-- Zero-allocation axle differential torque-splitting solver.
-- Guarantees exact torque conservation (leftTorqueNm + rightTorqueNm == inputTorqueNm)
-- and dissipative locking bounded by discrete wheel-pair rotational momentum.
function Differential.solveAxleInto(
	tune: AxleDiffTune,
	input: AxleDiffInput,
	dt: number,
	out: AxleDiffOutput
)
	local tIn = finiteOr(input.inputTorqueNm, 0)
	local omegaL = finiteOr(input.leftOmegaRadSec, 0)
	local omegaR = finiteOr(input.rightOmegaRadSec, 0)
	local safeDt = finiteOr(dt, 0)

	local avgOmega = 0.5 * (omegaL + omegaR)
	local isPower = math.abs(avgOmega) < POWER_OMEGA_EPS or (tIn * avgOmega >= 0)
	local deltaOmega = omegaL - omegaR
	local absDeltaOmega = math.abs(deltaOmega)

	local wheelInertia = math.max(finiteOr(tune.wheelInertiaKgm2, 0), 0)
	local energyBudget = if safeDt > 0 and wheelInertia > 0
		then (0.5 * wheelInertia * absDeltaOmega) / safeDt
		else 0

	local diffType = tune.diffType
	local maxLock = math.max(finiteOr(tune.maxLockTorqueNm, 0), 0)
	local capacity = 0

	if diffType == "Open" or safeDt <= 0 then
		capacity = 0
	elseif diffType == "Torsen" then
		local tbr = math.max(finiteOr(tune.torqueBiasRatio, 1), 1)
		local preload = math.max(finiteOr(tune.preloadTorqueNm, 0), 0)
		local fasterGrounded = if deltaOmega > 0
			then (input.leftGrounded ~= false)
			elseif deltaOmega < 0 then (input.rightGrounded ~= false)
			else (input.leftGrounded ~= false and input.rightGrounded ~= false)
		local biasCap = if fasterGrounded then 0.5 * math.abs(tIn) * ((tbr - 1) / (tbr + 1)) else 0
		capacity = math.min(biasCap + preload, maxLock)
	elseif diffType == "ClutchLSD" then
		local preload = math.max(finiteOr(tune.preloadTorqueNm, 0), 0)
		local visc = math.max(finiteOr(tune.viscousCoeffNms, 0), 0)
		local ramp = if isPower
			then math.clamp(finiteOr(tune.powerLockRatio, 0), 0, 1)
			else math.clamp(finiteOr(tune.coastLockRatio, 0), 0, 1)
		capacity = math.min(preload + 0.5 * ramp * math.abs(tIn) + visc * absDeltaOmega, maxLock)
	else
		capacity = maxLock
	end

	local lockMag = if absDeltaOmega > OMEGA_EPS then math.min(capacity, energyBudget) else 0
	local tTransfer = if deltaOmega > OMEGA_EPS
		then lockMag
		elseif deltaOmega < -OMEGA_EPS then -lockMag
		else 0
	local leftTorque = 0.5 * tIn - tTransfer
	local rightTorque = tIn - leftTorque

	out.leftTorqueNm = leftTorque
	out.rightTorqueNm = rightTorque
	out.lockingTorqueNm = tTransfer
	out.energyBudgetTorqueNm = energyBudget
	out.isLocked = diffType ~= "Open" and safeDt > 0 and capacity > 0 and energyBudget <= capacity
	out.isPower = isPower
end

-- Zero-allocation AWD center differential solver (static bias + active slip + viscous coupling).
-- Strictly conserves frontTorqueNm + rearTorqueNm == inputTorqueNm.
function Differential.solveCenterInto(
	tune: CenterDiffTune,
	input: CenterDiffInput,
	dt: number,
	out: CenterDiffOutput
)
	local tIn = finiteOr(input.inputTorqueNm, 0)
	local omegaF = finiteOr(input.frontAvgOmegaRadSec, 0)
	local omegaR = finiteOr(input.rearAvgOmegaRadSec, 0)
	local safeDt = finiteOr(dt, 0)

	local minBias = math.clamp(finiteOr(tune.minFrontBias, 0), 0, 1)
	local maxBias = math.clamp(finiteOr(tune.maxFrontBias, 1), minBias, 1)
	local staticBias = math.clamp(finiteOr(tune.staticFrontBias, 0.5), minBias, maxBias)
	local activeGain = math.max(finiteOr(tune.activeSlipGain, 0), 0)

	local slipDiff = 0
	if input.frontSlipRatio ~= nil and input.rearSlipRatio ~= nil then
		slipDiff = math.abs(finiteOr(input.frontSlipRatio, 0))
			- math.abs(finiteOr(input.rearSlipRatio, 0))
	else
		local refOmega = math.max(math.abs(omegaF), math.abs(omegaR), 1.0)
		slipDiff = (math.abs(omegaF) - math.abs(omegaR)) / refOmega
	end

	local dynamicFrontBias = math.clamp(staticBias - activeGain * slipDiff, minBias, maxBias)
	local deltaOmega = omegaF - omegaR
	local absDeltaOmega = math.abs(deltaOmega)

	local axleInertia = math.max(finiteOr(tune.axleInertiaKgm2, 0), 0)
	local energyBudget = if safeDt > 0 and axleInertia > 0
		then (0.5 * axleInertia * absDeltaOmega) / safeDt
		else 0

	local tCoupling = 0
	if safeDt > 0 and absDeltaOmega > OMEGA_EPS then
		local visc = math.max(finiteOr(tune.viscousCouplingNms, 0), 0)
		local preload = math.max(finiteOr(tune.preloadTorqueNm, 0), 0)
		local maxTransfer = math.max(finiteOr(tune.maxTransferTorqueNm, 0), 0)
		local mag = math.min(visc * absDeltaOmega + preload, maxTransfer, energyBudget)
		tCoupling = if deltaOmega > 0 then mag else -mag
	end

	local frontTorque = tIn * dynamicFrontBias - tCoupling
	local rearTorque = tIn - frontTorque

	out.frontTorqueNm = frontTorque
	out.rearTorqueNm = rearTorque
	out.couplingTorqueNm = tCoupling
	out.dynamicFrontBias = dynamicFrontBias
	out.energyBudgetTorqueNm = energyBudget
end

return table.freeze(Differential)
