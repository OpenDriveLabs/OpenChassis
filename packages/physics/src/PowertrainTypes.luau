--!strict
--!native
--!optimize 2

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
}

return table.freeze({})
