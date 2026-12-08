--!strict
--!native
--!optimize 2

export type FixedTimestepConfig = {
	stepSeconds: number,
	maxFrameDt: number,
	maxSubstepsPerFrame: number,
}

export type AccumulatorState = {
	accumulator: number,
	alpha: number,
	totalSteps: number,
}

local FixedTimestep = {}

function FixedTimestep.create(): AccumulatorState
	return {
		accumulator = 0,
		alpha = 0,
		totalSteps = 0,
	}
end

function FixedTimestep.reset(state: AccumulatorState)
	state.accumulator = 0
	state.alpha = 0
	state.totalSteps = 0
end

function FixedTimestep.advance(
	state: AccumulatorState,
	config: FixedTimestepConfig,
	frameDt: number,
	stepFn: (dt: number) -> ()
): number
	if frameDt ~= frameDt or frameDt <= 0 or frameDt == math.huge then
		return 0
	end

	local stepSeconds = config.stepSeconds
	if stepSeconds <= 0 then
		return 0
	end

	local clampedDt = math.min(frameDt, config.maxFrameDt)
	state.accumulator += clampedDt

	local substeps = 0
	local maxSubsteps = config.maxSubstepsPerFrame
	while state.accumulator >= stepSeconds and substeps < maxSubsteps do
		stepFn(stepSeconds)
		state.accumulator -= stepSeconds
		substeps += 1
		state.totalSteps += 1
	end

	-- Prevent spiral-of-death accumulator growth during prolonged frame hitches.
	if substeps == maxSubsteps and state.accumulator >= stepSeconds then
		state.accumulator = stepSeconds * 0.999
	end

	state.alpha = math.clamp(state.accumulator / stepSeconds, 0, 1)
	return substeps
end

return table.freeze(FixedTimestep)
