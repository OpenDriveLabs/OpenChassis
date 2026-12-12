--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)

local TuneTypes = require("../Shared/TuneTypes")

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
	transMode: TuneTypes.TransmissionMode,
	throttleOut: number,
	brakeOut: number,
	steerCurrent: number,
	clutchPressing: boolean,
	playerClutch: boolean,
	gear: number,
	currentRatio: number,
	shifting: boolean,
	rpm: number,
	torqueTotal: number,
	outTorque: number,

	pBrake: boolean,
	tcsEnabled: boolean,
	tcsActive: boolean,
	absEnabled: boolean,
	absActive: boolean,
	escEnabled: boolean,
	escActive: boolean,
	csEnabled: boolean,

	velocity: Vector3,
	oldVelocity: Vector3,
	acceleration: Vector3,
	centerCFrame: CFrame,
	-- Runtime step number and its raw deltaTimeSim (DriveBench trace pairing, spec
	-- wheel-contact-edge-force.md §5.4); behaviour-neutral.
	stepCount: number,
	stepDtSim: number,
	avgWheelSpeed: number,
	driveWheelSpeed: number,
	maxWheelSpin: number,
	wheelbaseMeters: number,
	trackWidthMeters: number,

	flipWaitClock: number,
	flipDebouncing: boolean,
	flipResetClock: number,

	powertrain: Physics.PowertrainState,
	powertrainOut: Physics.PowertrainOutput,
	assistsOut: Physics.AssistsOutput,
	boostBar: number,
	input: InputState,
}

export type VirtualInput = {
	throttle: number,
	brake: number,
	steer: number,
	pBrake: boolean?,
}

return table.freeze({})
