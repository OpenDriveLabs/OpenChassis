--!strict
--!native
--!optimize 2

local Units = require("@self/Units")

export type FixedTimestepConfig = {
	stepSeconds: number,
	maxFrameDt: number,
	maxSubstepsPerFrame: number,
}

local DEFAULT_TIMESTEP: FixedTimestepConfig = table.freeze({
	stepSeconds = 1 / 60,
	maxFrameDt = 0.1,
	maxSubstepsPerFrame = 6,
})

local Physics = {}

Physics.Units = Units
Physics.DEFAULT_TIMESTEP = DEFAULT_TIMESTEP

return table.freeze(Physics)
