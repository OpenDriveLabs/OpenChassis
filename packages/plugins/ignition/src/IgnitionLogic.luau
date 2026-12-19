--!strict

--- Pure ignition state machine for OpenChassis. Zero Roblox API dependencies; runs in Lune.

export type IgnitionPhase = "Off" | "Accessory" | "Cranking" | "Running" | "Stalled"
export type IgnitionFault =
	"Cooldown"
	| "LowBattery"
	| "CrankAborted"
	| "StarterOverheat"
	| "Stalled"

export type IgnitionConfig = {
	crankDurationSec: number,
	starterCooldownSec: number,
	maxCrankTimeSec: number,
	batteryDrainPerSec: number,
	batteryRechargePerSec: number,
	accessoryDrainPerSec: number,
	minCrankBattery: number,
	stallRpmThreshold: number,
	stallHoldSec: number,
}

export type IgnitionInput = {
	crankHeld: boolean,
	togglePressed: boolean,
	accessoryPressed: boolean?,
	engineRpm: number?,
	forceStall: boolean?,
}

export type IgnitionState = {
	phase: IgnitionPhase,
	preCrankPhase: IgnitionPhase,
	crankElapsedSec: number,
	cooldownRemainingSec: number,
	stallTimerSec: number,
	battery: number,
	torqueMultiplier: number,
	lastFault: IgnitionFault?,
}

type Phase = IgnitionPhase
type Fault = IgnitionFault
type Config = IgnitionConfig
type Input = IgnitionInput
type State = IgnitionState

local EPS = 1e-9

local DEFAULT_CONFIG: Config = table.freeze({
	crankDurationSec = 0.8,
	starterCooldownSec = 1.5,
	maxCrankTimeSec = 4.0,
	batteryDrainPerSec = 0.12,
	batteryRechargePerSec = 0.08,
	accessoryDrainPerSec = 0.002,
	minCrankBattery = 0.10,
	stallRpmThreshold = 350,
	stallHoldSec = 0.45,
})

local VALID_PHASES: { [string]: boolean } =
	{ Off = true, Accessory = true, Cranking = true, Running = true, Stalled = true }

local IgnitionLogic = {}
IgnitionLogic.DEFAULT_CONFIG = DEFAULT_CONFIG

local function isFinite(v: number): boolean
	return v == v and math.abs(v) < math.huge
end

local function posOr(v: number?, fallback: number, minVal: number): number
	if v == nil or not isFinite(v) then
		return fallback
	end
	return math.max(v, minVal)
end

local function tickCooldown(state: State, dt: number)
	local rem = state.cooldownRemainingSec - dt
	state.cooldownRemainingSec = if rem <= EPS then 0 else rem
end

local function setPhase(state: State, target: Phase, fault: Fault?)
	state.phase = target
	state.stallTimerSec = 0
	state.lastFault = fault
end

local function abortCrank(state: State, target: Phase, cooldownSec: number, fault: Fault)
	setPhase(state, target, fault)
	state.crankElapsedSec = 0
	state.cooldownRemainingSec = cooldownSec
end

local function stepCranking(state: State, input: Input, dt: number, cfg: Config)
	local cooldownSec = posOr(cfg.starterCooldownSec, DEFAULT_CONFIG.starterCooldownSec, 0)
	if not input.crankHeld then
		local target: Phase = if input.togglePressed then "Off" else state.preCrankPhase
		abortCrank(state, target, cooldownSec, "CrankAborted")
		return
	end

	local crankDur = posOr(cfg.crankDurationSec, DEFAULT_CONFIG.crankDurationSec, 0.01)
	local maxCrank = posOr(cfg.maxCrankTimeSec, DEFAULT_CONFIG.maxCrankTimeSec, 0.01)
	local drainRate = posOr(cfg.batteryDrainPerSec, DEFAULT_CONFIG.batteryDrainPerSec, 0)
	local crankDt = math.min(dt, math.max(0, math.min(crankDur, maxCrank) - state.crankElapsedSec))

	state.battery = math.clamp(state.battery - drainRate * crankDt, 0, 1)
	state.crankElapsedSec += crankDt

	if state.battery <= EPS then
		state.battery = 0
		abortCrank(state, state.preCrankPhase, cooldownSec, "LowBattery")
	elseif state.crankElapsedSec + EPS >= crankDur and crankDur <= maxCrank then
		state.phase = "Running"
		state.crankElapsedSec = 0
		state.stallTimerSec = 0
		state.cooldownRemainingSec = 0
		state.lastFault = nil
	elseif state.crankElapsedSec + EPS >= maxCrank then
		abortCrank(state, state.preCrankPhase, cooldownSec, "StarterOverheat")
	end
end

local function tryBeginCrank(state: State, input: Input, dt: number, cfg: Config): boolean
	if state.cooldownRemainingSec > EPS then
		tickCooldown(state, dt)
		state.lastFault = "Cooldown"
		return false
	end
	state.cooldownRemainingSec = 0

	local minBat = math.clamp(posOr(cfg.minCrankBattery, DEFAULT_CONFIG.minCrankBattery, 0), 0, 1)
	if state.battery + EPS < minBat then
		state.lastFault = "LowBattery"
		return false
	end

	state.preCrankPhase = state.phase
	state.phase = "Cranking"
	state.crankElapsedSec = 0
	state.stallTimerSec = 0
	state.lastFault = nil
	stepCranking(state, input, dt, cfg)
	return true
end

local function stepAccessoryDrain(state: State, dt: number, cfg: Config)
	local drain = posOr(cfg.accessoryDrainPerSec, DEFAULT_CONFIG.accessoryDrainPerSec, 0)
	local nextBat = state.battery - drain * dt
	if nextBat <= EPS then
		state.battery = 0
		state.phase = "Off"
		state.lastFault = "LowBattery"
	else
		state.battery = math.clamp(nextBat, 0, 1)
	end
end

local function stepRunning(state: State, input: Input, dt: number, cfg: Config)
	tickCooldown(state, dt)
	local recharge = posOr(cfg.batteryRechargePerSec, DEFAULT_CONFIG.batteryRechargePerSec, 0)
	state.battery = math.clamp(state.battery + recharge * dt, 0, 1)

	if input.togglePressed then
		setPhase(state, "Off", nil)
	elseif input.accessoryPressed == true then
		setPhase(state, "Accessory", nil)
	elseif input.forceStall == true then
		setPhase(state, "Stalled", "Stalled")
	elseif input.engineRpm ~= nil and isFinite(input.engineRpm) then
		local stallRpm = posOr(cfg.stallRpmThreshold, DEFAULT_CONFIG.stallRpmThreshold, 0)
		local stallHold = posOr(cfg.stallHoldSec, DEFAULT_CONFIG.stallHoldSec, 0.01)
		if input.engineRpm < stallRpm then
			state.stallTimerSec += dt
			if state.stallTimerSec + EPS >= stallHold then
				setPhase(state, "Stalled", "Stalled")
			end
		else
			state.stallTimerSec = 0
		end
	end
end

function IgnitionLogic.resetState(state: State, phase: Phase?, battery: number?): State
	local resolved: Phase = if phase ~= nil and VALID_PHASES[phase] then phase else "Off"
	state.phase = resolved
	state.preCrankPhase = if resolved == "Cranking" then "Off" else resolved
	state.crankElapsedSec = 0
	state.cooldownRemainingSec = 0
	state.stallTimerSec = 0
	state.battery = if battery ~= nil and isFinite(battery) then math.clamp(battery, 0, 1) else 1
	state.torqueMultiplier = if resolved == "Running" then 1 else 0
	state.lastFault = nil
	return state
end

function IgnitionLogic.createState(phase: Phase?, battery: number?): State
	local state: State = {
		phase = "Off",
		preCrankPhase = "Off",
		crankElapsedSec = 0,
		cooldownRemainingSec = 0,
		stallTimerSec = 0,
		battery = 1,
		torqueMultiplier = 0,
		lastFault = nil,
	}
	return IgnitionLogic.resetState(state, phase, battery)
end

function IgnitionLogic.getTorqueMultiplier(state: State): number
	return if state.phase == "Running" then 1 else 0
end

function IgnitionLogic.isRunning(state: State): boolean
	return state.phase == "Running"
end

function IgnitionLogic.canCrank(state: State, config: Config?): boolean
	local p = state.phase
	if (p ~= "Off" and p ~= "Accessory" and p ~= "Stalled") or state.cooldownRemainingSec > EPS then
		return false
	end
	local cfg = config or DEFAULT_CONFIG
	local minBat = math.clamp(posOr(cfg.minCrankBattery, DEFAULT_CONFIG.minCrankBattery, 0), 0, 1)
	return state.battery + EPS >= minBat
end

function IgnitionLogic.crankProgress(state: State, config: Config?): number
	if state.phase == "Running" then
		return 1
	elseif state.phase ~= "Cranking" then
		return 0
	end
	local cfg = config or DEFAULT_CONFIG
	local crankDur = posOr(cfg.crankDurationSec, DEFAULT_CONFIG.crankDurationSec, 0.01)
	return math.clamp(state.crankElapsedSec / crankDur, 0, 1)
end

function IgnitionLogic.step(state: State, input: Input, dt: number, config: Config?): State
	if not isFinite(dt) or dt <= 0 then
		state.torqueMultiplier = if state.phase == "Running" then 1 else 0
		return state
	end

	local cfg = config or DEFAULT_CONFIG
	local phase: Phase = state.phase
	if phase == "Cranking" then
		stepCranking(state, input, dt, cfg)
	elseif phase == "Running" then
		stepRunning(state, input, dt, cfg)
	elseif input.crankHeld then
		if not tryBeginCrank(state, input, dt, cfg) and phase == "Accessory" then
			stepAccessoryDrain(state, dt, cfg)
		end
	else
		tickCooldown(state, dt)
		if phase == "Off" and (input.accessoryPressed == true or input.togglePressed) then
			setPhase(state, "Accessory", nil)
		elseif phase == "Accessory" then
			if input.togglePressed or input.accessoryPressed == true then
				setPhase(state, "Off", nil)
			else
				stepAccessoryDrain(state, dt, cfg)
			end
		elseif phase == "Stalled" then
			if input.togglePressed then
				setPhase(state, "Off", nil)
			elseif input.accessoryPressed == true then
				setPhase(state, "Accessory", nil)
			end
		end
	end

	state.torqueMultiplier = if state.phase == "Running" then 1 else 0
	return state
end

return table.freeze(IgnitionLogic)
