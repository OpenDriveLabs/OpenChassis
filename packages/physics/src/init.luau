--!strict
--!native
--!optimize 2

local Assists = require("@self/Assists")
local ContactSolve = require("@self/ContactSolve")
local FixedTimestep = require("@self/FixedTimestep")
local ForcedInduction = require("@self/ForcedInduction")
local PacejkaTire = require("@self/PacejkaTire")
local Powertrain = require("@self/Powertrain")
local Steering = require("@self/Steering")
local SurfaceMap = require("@self/SurfaceMap")
local Suspension = require("@self/Suspension")
local Tire = require("@self/Tire")
local Units = require("@self/Units")
local WheelContact = require("@self/WheelContact")

export type FixedTimestepConfig = FixedTimestep.FixedTimestepConfig
export type AccumulatorState = FixedTimestep.AccumulatorState
export type SuspensionCornerTune = Suspension.SuspensionCornerTune
export type CornerCalibration = Suspension.CornerCalibration
export type CornerInput = Suspension.CornerInput
export type CornerOutput = Suspension.CornerOutput
export type ContactCandidate = WheelContact.ContactCandidate
export type BasicTireTune = Tire.BasicTireTune
export type TireCornerInput = Tire.TireCornerInput
export type TireCornerOutput = Tire.TireCornerOutput
export type PacejkaTireTune = PacejkaTire.PacejkaTireTune
export type PacejkaCornerInput = PacejkaTire.PacejkaCornerInput
export type PacejkaCornerOutput = PacejkaTire.PacejkaCornerOutput
export type TireCompoundId = SurfaceMap.TireCompoundId
export type ResolvedSurfaceGrip = SurfaceMap.ResolvedSurfaceGrip
export type BasicSteeringTune = Steering.BasicSteeringTune
export type ForcedInductionType = ForcedInduction.ForcedInductionType
export type ForcedInductionTune = ForcedInduction.ForcedInductionTune
export type ForcedInductionState = ForcedInduction.ForcedInductionState
export type TransmissionMode = Powertrain.TransmissionMode
export type BasicPowertrainTune = Powertrain.BasicPowertrainTune
export type PowertrainState = Powertrain.PowertrainState
export type PowertrainInput = Powertrain.PowertrainInput
export type PowertrainOutput = Powertrain.PowertrainOutput
export type AssistsTune = Assists.AssistsTune
export type AssistsInput = Assists.AssistsInput
export type AssistsOutput = Assists.AssistsOutput

local DEFAULT_TIMESTEP: FixedTimestepConfig = table.freeze({
	stepSeconds = 1 / 60,
	maxFrameDt = 0.1,
	maxSubstepsPerFrame = 6,
})

local Physics = {}

Physics.Units = Units
Physics.FixedTimestep = FixedTimestep
Physics.Suspension = Suspension
Physics.WheelContact = WheelContact
Physics.ContactSolve = ContactSolve
Physics.Tire = Tire
Physics.PacejkaTire = PacejkaTire
Physics.SurfaceMap = SurfaceMap
Physics.Steering = Steering
Physics.ForcedInduction = ForcedInduction
Physics.Powertrain = Powertrain
Physics.Assists = Assists
Physics.DEFAULT_TIMESTEP = DEFAULT_TIMESTEP

return table.freeze(Physics)
