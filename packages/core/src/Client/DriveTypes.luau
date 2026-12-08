--!strict

local TuneTypes = require("../Shared/TuneTypes")

export type WheelRuntime = {
	part: BasePart,
	name: string,
	isFront: boolean,
	driven: boolean,
	canSteer: number,
	oppositeWheel: WheelRuntime?,
	size: Vector3,
	base: BasePart?,
	arm: BasePart?,
	steer: Instance?,
	steerAttach0: Attachment?,
	av: HingeConstraint?,
	bv: HingeConstraint?,
	speedSamples: { number },
	avgRotSpeed: number,
	rotVelocityMag: number,
	wheelVelocityMag: number,
	tcsRatio: number,
	absRatio: number,
	escRatio: number,
}

export type InputState = {
	rawThrottle: number,
	rawBrake: number,
	steerTarget: number,
	steerLeftHeld: boolean,
	steerRightHeld: boolean,
	mouseSteerActive: boolean,
	lastInputGamepad: boolean,
	lastInputMobile: boolean,
	clutchHeld: boolean,
	shiftUpQueued: boolean,
	shiftDownQueued: boolean,
}

export type DriveState = {
	isOn: boolean,
	starting: boolean,
	autoClutch: boolean,
	parkingGearEnabled: boolean,
	parkingGearOffset: number,

	throttleSmoothed: number,
	throttleOut: number,
	brakeSmoothed: number,
	brakeOut: number,
	steerCurrent: number,

	clutchValue: number,
	clutchPressing: boolean,
	playerClutch: boolean,
	clutchKick: number,
	clutchModulate: number,
	stallOk: boolean,
	ignitionStartClock: number,

	gear: number,
	transMode: TuneTypes.TransmissionMode,
	currentRatio: number,
	cvtRatio: number,
	shifting: boolean,
	shiftDirection: number,
	shiftTimer: number,
	revLimiting: boolean,

	rpm: number,
	goalRpm: number,
	torqueTotal: number,
	hpTotal: number,
	turboBoost: number,
	superBoost: number,
	flywheelEnergy: number,
	outTorque: number,
	speedLimitRadSec: number,

	pBrake: boolean,
	tcsEnabled: boolean,
	tcsActive: boolean,
	absEnabled: boolean,
	absActive: boolean,
	escEnabled: boolean,
	escActive: boolean,
	csEnabled: boolean,
	csActive: boolean,
	csAmt: number,

	velocity: Vector3,
	oldVelocity: Vector3,
	acceleration: Vector3,
	centerCFrame: CFrame,
	avgWheelSpeed: number,
	driveWheelSpeed: number,
	maxWheelSpin: number,
	wheelDiameter: number,
	wheelDiameterRatio: number,
	frontWheelCount: number,
	rearWheelCount: number,
	drivenWheelCount: number,

	flipWaitClock: number,
	flipDebouncing: boolean,
	flipResetClock: number,
	initialAutoShiftVers: TuneTypes.AutoShiftVers,
	globalTemperatureC: number,

	input: InputState,
}

export type VirtualInput = {
	throttle: number,
	brake: number,
	steer: number,
	pBrake: boolean?,
}

return table.freeze({})
