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

export type BasicTireTune = Physics.BasicTireTune
export type BasicSteeringTune = Physics.BasicSteeringTune
export type BasicPowertrainTune = Physics.BasicPowertrainTune

return table.freeze({})
