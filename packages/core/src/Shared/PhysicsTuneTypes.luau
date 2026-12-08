--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)

export type ShapecastSuspensionTune = {
	FrontFrequencyHz: number,
	RearFrequencyHz: number,
	FrontDampingBump: number,
	FrontDampingRebound: number,
	RearDampingBump: number,
	RearDampingRebound: number,
	FrontRestLengthMeters: number,
	RearRestLengthMeters: number,
	BumpStopRatio: number,
	BumpStopStiffnessRatio: number,
	CastStartMarginMeters: number,
	VisualGripMu: number,
}

export type ArbCamberTune = {
	frontArbStiffnessNm: number,
	rearArbStiffnessNm: number,
	frontStaticCamberDeg: number,
	rearStaticCamberDeg: number,
	frontCamberGainDegPerM: number,
	rearCamberGainDegPerM: number,
}

export type BasicTireTune = Physics.BasicTireTune
export type PacejkaTireTune = Physics.PacejkaTireTune
export type TireCompoundId = Physics.TireCompoundId
export type BasicSteeringTune = Physics.BasicSteeringTune
export type BasicPowertrainTune = Physics.BasicPowertrainTune
export type ForcedInductionTune = Physics.ForcedInductionTune
export type AssistsTune = Physics.AssistsTune

export type SimcadeTune = {
	tireCompound: TireCompoundId,
	pacejkaTire: PacejkaTireTune,
	arbCamber: ArbCamberTune,
	assists: AssistsTune,
	forcedInduction: ForcedInductionTune,
}

return table.freeze({})
