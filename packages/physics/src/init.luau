--!strict
--!native
--!optimize 2

local FixedTimestep = require("@self/FixedTimestep")
local Suspension = require("@self/Suspension")
local Units = require("@self/Units")

export type FixedTimestepConfig = FixedTimestep.FixedTimestepConfig
export type AccumulatorState = FixedTimestep.AccumulatorState
export type SuspensionCornerTune = Suspension.SuspensionCornerTune
export type CornerCalibration = Suspension.CornerCalibration
export type CornerInput = Suspension.CornerInput
export type CornerOutput = Suspension.CornerOutput

local DEFAULT_TIMESTEP: FixedTimestepConfig = table.freeze({
	stepSeconds = 1 / 60,
	maxFrameDt = 0.1,
	maxSubstepsPerFrame = 6,
})

local Physics = {}

Physics.Units = Units
Physics.FixedTimestep = FixedTimestep
Physics.Suspension = Suspension
Physics.DEFAULT_TIMESTEP = DEFAULT_TIMESTEP

return table.freeze(Physics)
