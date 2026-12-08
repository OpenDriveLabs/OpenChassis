--!strict
--!native
--!optimize 2

local FixedTimestep = require("@self/FixedTimestep")
local Powertrain = require("@self/Powertrain")
local Steering = require("@self/Steering")
local Suspension = require("@self/Suspension")
local Tire = require("@self/Tire")
local Units = require("@self/Units")

export type FixedTimestepConfig = FixedTimestep.FixedTimestepConfig
export type AccumulatorState = FixedTimestep.AccumulatorState
export type SuspensionCornerTune = Suspension.SuspensionCornerTune
export type CornerCalibration = Suspension.CornerCalibration
export type CornerInput = Suspension.CornerInput
export type CornerOutput = Suspension.CornerOutput
export type BasicTireTune = Tire.BasicTireTune
export type TireCornerInput = Tire.TireCornerInput
export type TireCornerOutput = Tire.TireCornerOutput
export type BasicSteeringTune = Steering.BasicSteeringTune
export type BasicPowertrainTune = Powertrain.BasicPowertrainTune
export type PowertrainState = Powertrain.PowertrainState
export type PowertrainInput = Powertrain.PowertrainInput
export type PowertrainOutput = Powertrain.PowertrainOutput

local DEFAULT_TIMESTEP: FixedTimestepConfig = table.freeze({
	stepSeconds = 1 / 60,
	maxFrameDt = 0.1,
	maxSubstepsPerFrame = 6,
})

local Physics = {}

Physics.Units = Units
Physics.FixedTimestep = FixedTimestep
Physics.Suspension = Suspension
Physics.Tire = Tire
Physics.Steering = Steering
Physics.Powertrain = Powertrain
Physics.DEFAULT_TIMESTEP = DEFAULT_TIMESTEP

return table.freeze(Physics)
