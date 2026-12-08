--!strict
--!native
--!optimize 2

export type ForcedInductionType = "None" | "Turbo" | "Supercharger"

export type ForcedInductionTune = {
	inductionType: ForcedInductionType,
	maxBoostBar: number,
	spoolStartRpm: number,
	peakBoostRpm: number,
	spoolUpRate: number,
	spoolDownRate: number,
	torqueGainPerBar: number,
	superchargerParasiticLoss: number,
}

export type ForcedInductionState = {
	boostBar: number,
}

local MAX_EXP_ARG = 50

local ForcedInduction = {}

function ForcedInduction.createState(): ForcedInductionState
	return {
		boostBar = 0,
	}
end

function ForcedInduction.resetState(state: ForcedInductionState)
	state.boostBar = 0
end

function ForcedInduction.step(
	state: ForcedInductionState,
	tune: ForcedInductionTune,
	rpm: number,
	throttleCmd: number,
	isOn: boolean,
	dt: number,
	redlineRpm: number
): number
	if not isOn or tune.inductionType == "None" or tune.maxBoostBar <= 0 then
		state.boostBar = 0
		return 1
	end

	local maxBoost = math.max(tune.maxBoostBar, 0)
	local safeDt = math.max(dt, 0)
	local throttle = math.clamp(throttleCmd, 0, 1)

	if tune.inductionType == "Turbo" then
		local span = math.max(tune.peakBoostRpm - tune.spoolStartRpm, 100)
		local rpmNorm = math.clamp((rpm - tune.spoolStartRpm) / span, 0, 1)
		local targetBoost = maxBoost * rpmNorm * throttle * throttle
		local rate = if targetBoost >= state.boostBar
			then math.max(tune.spoolUpRate, 0)
			else math.max(tune.spoolDownRate, 0)
		local alpha = 1 - math.exp(-math.clamp(rate * safeDt, 0, MAX_EXP_ARG))
		state.boostBar = state.boostBar + (targetBoost - state.boostBar) * alpha
		return math.max(0.5, 1 + state.boostBar * math.max(tune.torqueGainPerBar, 0))
	end

	local safeRedline = math.max(redlineRpm, 1000)
	local rpmRatio = math.clamp(rpm / safeRedline, 0, 1)
	state.boostBar = maxBoost * rpmRatio * (0.25 + 0.75 * throttle)
	local gain = state.boostBar * math.max(tune.torqueGainPerBar, 0)
	local loss = math.max(tune.superchargerParasiticLoss, 0) * rpmRatio * rpmRatio
	return math.max(0.5, 1 + gain - loss)
end

return table.freeze(ForcedInduction)
