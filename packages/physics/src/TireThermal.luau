--!strict
--!native
--!optimize 2

-- 3-node tire thermal, wear, ideal-gas hot pressure, and wet/aquaplaning solver (pure SI, 0 alloc).
-- Implicit Backward Euler 3x3 tridiagonal solve (04-tires/05 & 07-rolling-resistance-surfaces-water).

export type ThermalConfig = {
	treadCapacityJK: number,
	carcassCapacityJK: number,
	gasCapacityJK: number,
	treadToCarcassWK: number,
	carcassToGasWK: number,
	gasToRimWK: number,
	airConvectionBaseWK: number,
	airConvectionSpeedWK: number,
	sidewallConvectionBaseWK: number,
	sidewallConvectionSpeedWK: number,
	roadConductionWK: number,
	wetCoolingBoostWK: number,
	slipHeatFraction: number,
	rollingResistanceCoeff: number,
	optimalTempC: number,
	coldSpreadC: number,
	hotSpreadC: number,
	minThermalGripMult: number,
	wearRatePerJoule: number,
	overheatWearRatePerC: number,
	maxWearDryGripLoss: number,
	initialTreadDepthM: number,
	grooveDrainageFactor: number,
	wetRetention: number,
	coldPressurePa: number,
	referenceTempC: number,
}

export type ThermalState = {
	treadTempC: number,
	carcassTempC: number,
	gasTempC: number,
	wear: number,
}

export type ThermalInput = {
	fxN: number,
	fyN: number,
	slipVelXMs: number,
	slipVelYMs: number,
	normalLoadN: number,
	speedMs: number,
	ambientTempC: number,
	roadTempC: number?,
	rimTempC: number?,
	waterDepthM: number?,
	coldPressurePa: number?,
}

export type ThermalOutput = {
	treadTempC: number,
	carcassTempC: number,
	gasTempC: number,
	wear: number,
	remainingTreadDepthM: number,
	slipPowerW: number,
	hysteresisPowerW: number,
	hotPressurePa: number,
	hotAbsolutePressurePa: number,
	thermalGripMultiplier: number,
	wearGripMultiplier: number,
	wetGripMultiplier: number,
	totalGripMultiplier: number,
	hydroplaningSpeedMs: number,
	aquaplaningRatio: number,
}

type C = ThermalConfig
type S = ThermalState
type I = ThermalInput
type O = ThermalOutput

local KELVIN_OFFSET, ATMOSPHERIC_PRESSURE_PA = 273.15, 101325
local HORNE_MS_PER_SQRT_KPA = 6.34 / 3.6 -- NASA Horne: Vp [km/h] = 6.34 * sqrt(p [kPa])
local MIN_T, MAX_T, MIN_CAP = -60, 400, 10

local function fin(v: number, fb: number): number
	return if v - v == 0 then v else fb
end

local function nn(v: number, fb: number): number
	return math.max(if v - v == 0 then v else fb, 0)
end

local function cl(v: number, fb: number, lo: number, hi: number): number
	return math.clamp(if v - v == 0 then v else fb, lo, hi)
end

local function tcl(v: number, fb: number): number
	return math.clamp(if v - v == 0 then v else fb, MIN_T, MAX_T)
end

local function smoothstep(e0: number, e1: number, x: number): number
	local t = if e1 > e0 then math.clamp((x - e0) / (e1 - e0), 0, 1) elseif x >= e1 then 1 else 0
	return t * t * (3 - 2 * t)
end

local STREET_PRESET: C = table.freeze({
	treadCapacityJK = 1200,
	carcassCapacityJK = 4500,
	gasCapacityJK = 220,
	treadToCarcassWK = 70,
	carcassToGasWK = 22,
	gasToRimWK = 4,
	airConvectionBaseWK = 10,
	airConvectionSpeedWK = 6.5,
	sidewallConvectionBaseWK = 5,
	sidewallConvectionSpeedWK = 3.0,
	roadConductionWK = 24,
	wetCoolingBoostWK = 110,
	slipHeatFraction = 0.55,
	rollingResistanceCoeff = 0.0085,
	optimalTempC = 55,
	coldSpreadC = 45,
	hotSpreadC = 55,
	minThermalGripMult = 0.80,
	wearRatePerJoule = 4.0e-8,
	overheatWearRatePerC = 0.025,
	maxWearDryGripLoss = 0.18,
	initialTreadDepthM = 0.008,
	grooveDrainageFactor = 0.50,
	wetRetention = 0.76,
	coldPressurePa = 220000,
	referenceTempC = 20,
})

local function buildPresets(): { [string]: C }
	local sp, sl = table.clone(STREET_PRESET), table.clone(STREET_PRESET)
	sp.rollingResistanceCoeff, sp.optimalTempC = 0.0100, 75
	sp.coldSpreadC, sp.hotSpreadC, sp.minThermalGripMult = 40, 40, 0.72
	sp.wearRatePerJoule, sp.initialTreadDepthM = 1.0e-7, 0.0075
	sp.grooveDrainageFactor, sp.wetRetention = 0.45, 0.72
	sl.treadCapacityJK, sl.rollingResistanceCoeff = 1100, 0.0130
	sl.optimalTempC, sl.coldSpreadC, sl.hotSpreadC = 95, 30, 25
	sl.minThermalGripMult, sl.wearRatePerJoule, sl.overheatWearRatePerC = 0.55, 2.5e-7, 0.05
	sl.maxWearDryGripLoss, sl.initialTreadDepthM = 0.25, 0.0
	sl.grooveDrainageFactor, sl.wetRetention, sl.coldPressurePa = 0.0, 0.28, 190000
	local spF, slF = table.freeze(sp), table.freeze(sl)
	return table.freeze({ Street = STREET_PRESET, Sport = spF, Slick = slF })
end

-- Ideal gas hot pressure at constant cavity volume (05 §5.4): p_abs = p_abs0 * (Tgas_K / Tref_K).
local function hotPressure(pColdG: number, refC: number, gasC: number): (number, number)
	local pCold = nn(pColdG, 0)
	local tRefK = math.max(fin(refC, 20) + KELVIN_OFFSET, 100)
	local tGasK = math.max(fin(gasC, 20) + KELVIN_OFFSET, 100)
	local pAbsHot = (pCold + ATMOSPHERIC_PRESSURE_PA) * (tGasK / tRefK)
	return math.max(0, pAbsHot - ATMOSPHERIC_PRESSURE_PA), pAbsHot
end

-- Asymmetric Gaussian compound grip-vs-tread-temperature bell curve peaking at 1.0 at optimalTempC.
local function thermGrip(cfg: C, treadTempC: number): number
	local opt = fin(cfg.optimalTempC, 65)
	local diff = fin(treadTempC, opt) - opt
	local floor = cl(cfg.minThermalGripMult, 0.75, 0.1, 1.0)
	local z = diff / math.max(fin(if diff < 0 then cfg.coldSpreadC else cfg.hotSpreadC, 40), 1)
	return floor + (1 - floor) * math.exp(-math.min(0.5 * z * z, 50))
end

-- NASA Horne critical aquaplaning speed adjusted for water depth and remaining tread grooves.
local function aquaSpeed(pPa: number, wM: number, trM: number, drain: number): number
	local vp = HORNE_MS_PER_SQRT_KPA * math.sqrt(math.max(fin(pPa, 0), 1000) * 0.001)
	local depth = nn(wM, 0)
	if depth <= 0 then
		return vp
	end
	local drainM = nn(trM, 0) * cl(drain, 0.45, 0, 1) + 0.0005
	return vp * math.clamp(1 / (0.65 + 0.35 * math.sqrt(depth / drainM)), 0.45, 1.35)
end

-- Wet film + dynamic aquaplaning grip multiplier (07 §7.3).
local function wetGrip(cfg: C, vMs: number, pPa: number, wM: number, trM: number)
	local depth = nn(wM, 0)
	local vp = aquaSpeed(pPa, depth, trM, cfg.grooveDrainageFactor)
	if depth <= 0 then
		return 1, 0, vp
	end
	local baseWet = 1 - (1 - cl(cfg.wetRetention, 0.72, 0.15, 1.0)) * smoothstep(0, 0.0005, depth)
	local aqua = smoothstep(0.0005, 0.004, depth) * smoothstep(0.6 * vp, vp, math.abs(fin(vMs, 0)))
	return math.max(0.08, baseWet * (1 - 0.90 * aqua)), aqua, vp
end

local function resetState(state: S, ambientTempC: number?, initialWear: number?)
	local t0 = tcl(ambientTempC or 20, 20)
	state.treadTempC, state.carcassTempC, state.gasTempC = t0, t0, t0
	state.wear = cl(initialWear or 0, 0, 0, 1)
end

local function createState(ambientTempC: number?, initialWear: number?): S
	local state = ({} :: any) :: S
	resetState(state, ambientTempC, initialWear)
	return state
end

local function newOutput(): O
	local out = ({} :: any) :: O
	out.treadTempC, out.carcassTempC, out.gasTempC, out.wear = 20, 20, 20, 0
	out.remainingTreadDepthM, out.slipPowerW, out.hysteresisPowerW = 0.008, 0, 0
	out.hotPressurePa, out.hotAbsolutePressurePa = 220000, 220000 + ATMOSPHERIC_PRESSURE_PA
	out.thermalGripMultiplier, out.wearGripMultiplier, out.wetGripMultiplier = 1, 1, 1
	out.totalGripMultiplier, out.hydroplaningSpeedMs, out.aquaplaningRatio = 1, 26, 0
	return out
end

-- Unconditionally stable Backward Euler 3-node thermal + wear + pressure + wet grip step. Zero alloc.
local function stepInto(cfg: C, state: S, inp: I, dt: number, out: O)
	local tAmb = tcl(inp.ambientTempC, 20)
	local tRoad, tRim = tcl(inp.roadTempC or tAmb, tAmb), tcl(inp.rimTempC or tAmb, tAmb)
	local tT, tC = tcl(state.treadTempC, tAmb), tcl(state.carcassTempC, tAmb)
	local tG, wear = tcl(state.gasTempC, tAmb), cl(state.wear, 0, 0, 1)

	local fx, fy = fin(inp.fxN, 0), fin(inp.fyN, 0)
	local vsx, vsy = fin(inp.slipVelXMs, 0), fin(inp.slipVelYMs, 0)
	local fz, speed = nn(inp.normalLoadN, 0), math.abs(fin(inp.speedMs, 0))
	local waterM, safeDt = nn(inp.waterDepthM or 0, 0), fin(dt, 0)
	local slipP = math.abs(fx * vsx) + math.abs(fy * vsy)
	local hystP = nn(cfg.rollingResistanceCoeff, 0.01) * fz * speed

	if safeDt > 0 then
		local vPow, invDt = speed ^ 0.8, 1 / safeDt
		local hTc, hCg, hGr =
			nn(cfg.treadToCarcassWK, 70), nn(cfg.carcassToGasWK, 22), nn(cfg.gasToRimWK, 4)
		local hAir = nn(cfg.airConvectionBaseWK, 10) + nn(cfg.airConvectionSpeedWK, 6.5) * vPow
		local hSide = nn(cfg.sidewallConvectionBaseWK, 5)
			+ nn(cfg.sidewallConvectionSpeedWK, 3) * vPow
		local roadC = nn(cfg.roadConductionWK, 24)
			+ nn(cfg.wetCoolingBoostWK, 110) * math.clamp(waterM / 0.003, 0, 1)
		local hRoad = if fz > 0 then roadC else 0

		local cT = math.max(fin(cfg.treadCapacityJK, 1200), MIN_CAP) * invDt
		local cC = math.max(fin(cfg.carcassCapacityJK, 4500), MIN_CAP) * invDt
		local cG = math.max(fin(cfg.gasCapacityJK, 220), MIN_CAP) * invDt
		local a1, a2, a3 = cT + hTc + hAir + hRoad, cC + hTc + hCg + hSide, cG + hCg + hGr
		local qT = slipP * cl(cfg.slipHeatFraction, 0.55, 0, 1)
		local r1 = cT * tT + qT + hAir * tAmb + hRoad * tRoad
		local r2, r3 = cC * tC + hystP + hSide * tAmb, cG * tG + hGr * tRim

		local d2, b2 = a2 - (hTc * hTc) / a1, r2 + (hTc / a1) * r1
		local d3, b3 = a3 - (hCg * hCg) / d2, r3 + (hCg / d2) * b2
		tG = math.clamp(b3 / d3, MIN_T, MAX_T)
		tC = math.clamp((b2 + hCg * tG) / d2, MIN_T, MAX_T)
		tT = math.clamp((r1 + hTc * tC) / a1, MIN_T, MAX_T)

		local hotLim = fin(cfg.optimalTempC, 65) + math.max(fin(cfg.hotSpreadC, 40), 1)
		local ohScale = 1
			+ math.min(math.max(0, tT - hotLim) * nn(cfg.overheatWearRatePerC, 0.025), 4)
		wear = math.clamp(wear + nn(cfg.wearRatePerJoule, 4e-8) * ohScale * slipP * safeDt, 0, 1)
	end

	state.treadTempC, state.carcassTempC, state.gasTempC, state.wear = tT, tC, tG, wear
	local remTread = nn(cfg.initialTreadDepthM, 0.008) * (1 - wear)
	local pCold = if inp.coldPressurePa ~= nil then inp.coldPressurePa else cfg.coldPressurePa
	local hotG, hotA = hotPressure(pCold, cfg.referenceTempC, tG)
	local thM = thermGrip(cfg, tT)
	local wrM = 1 - cl(cfg.maxWearDryGripLoss, 0.18, 0, 0.6) * smoothstep(0.75, 1.0, wear)
	local wtM, aqua, vp = wetGrip(cfg, speed, hotG, waterM, remTread)

	out.treadTempC, out.carcassTempC, out.gasTempC, out.wear = tT, tC, tG, wear
	out.remainingTreadDepthM, out.slipPowerW, out.hysteresisPowerW = remTread, slipP, hystP
	out.hotPressurePa, out.hotAbsolutePressurePa = hotG, hotA
	out.thermalGripMultiplier, out.wearGripMultiplier, out.wetGripMultiplier = thM, wrM, wtM
	out.totalGripMultiplier, out.hydroplaningSpeedMs, out.aquaplaningRatio =
		thM * wrM * wtM, vp, aqua
end

local function step(cfg: C, state: S, inp: I, dt: number): O
	local out = newOutput()
	stepInto(cfg, state, inp, dt, out)
	return out
end

return table.freeze({
	KELVIN_OFFSET = KELVIN_OFFSET,
	ATMOSPHERIC_PRESSURE_PA = ATMOSPHERIC_PRESSURE_PA,
	PRESETS = buildPresets(),
	computeHotPressurePa = hotPressure,
	computeThermalGripMultiplier = thermGrip,
	computeAquaplaningSpeedMs = aquaSpeed,
	computeWetGripMultiplier = wetGrip,
	createState = createState,
	resetState = resetState,
	newOutput = newOutput,
	stepInto = stepInto,
	step = step,
})
