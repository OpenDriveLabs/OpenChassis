--!strict
--!native
--!optimize 2

local ForcedInduction = require("./ForcedInduction")

export type TransmissionMode = "Auto" | "DCT" | "Manual"

export type BasicPowertrainTune = {
	idleRpm: number,
	peakTorqueRpm: number,
	redlineRpm: number,
	shiftUpRpm: number,
	shiftDownRpm: number,
	revBounceRpm: number,
	idleTorqueNm: number,
	peakTorqueNm: number,
	redlineTorqueNm: number,
	finalDrive: number,
	gearRatios: { number },
	reverseRatio: number,
	drivetrainEfficiency: number,
	shiftDurationSec: number,
	driveBias: number,
	maxBrakeTorqueNm: number,
	brakeBias: number,
	maxPBrakeTorqueNm: number,
	pBrakeBias: number,
	engineBrakeTorqueNm: number,
	aeroDragFactor: number,
	reverseSpeedLimitMs: number,
	rpmResponseRate: number,
	clutchEngageSpeedMs: number,
	throttleRiseRate: number,
	throttleFallRate: number,
	brakeRiseRate: number,
	brakeFallRate: number,
	dctShiftDurationSec: number?,
	dctTorqueRetention: number?,
	forcedInduction: ForcedInduction.ForcedInductionTune?,
}

export type PowertrainState = {
	rpm: number,
	gear: number,
	shifting: boolean,
	shiftTimer: number,
	shiftTargetGear: number,
	throttleSmoothed: number,
	brakeSmoothed: number,
	throttleOut: number,
	brakeOut: number,
	revLimiting: boolean,
	torqueNm: number,
	currentRatio: number,
	clutchEngage: number,
	forcedInduction: ForcedInduction.ForcedInductionState,
}

export type PowertrainInput = {
	rawThrottle: number,
	rawBrake: number,
	forwardSpeedMs: number,
	driveWheelAvgRadSec: number,
	autoMode: boolean,
	pBrake: boolean,
	clutchHeld: boolean,
	shiftUpQueued: boolean,
	shiftDownQueued: boolean,
	isOn: boolean,
	transMode: TransmissionMode?,
	torqueMultiplier: number?,
	launchControlActive: boolean?,
	launchRpm: number?,
}

export type PowertrainOutput = {
	wheelDriveTorqueNm: number,
	serviceBrakeTorqueNm: number,
	pBrakeTorqueNm: number,
	engineBrakeTorqueNm: number,
	aeroDragN: number,
	engineTorqueNm: number,
	rpm: number,
	gear: number,
	shifting: boolean,
	throttleOut: number,
	brakeOut: number,
	currentRatio: number,
	boostBar: number,
}

return table.freeze({})
