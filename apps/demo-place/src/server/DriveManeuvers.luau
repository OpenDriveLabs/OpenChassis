--!strict

local TelemetryRecorder = require(script.Parent.TelemetryRecorder)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)
local VirtualDriverBridge = require(script.Parent.VirtualDriverBridge)

export type ManeuverResult = {
	name: string,
	passed: boolean,
	details: string,
	metrics: { [string]: any }?,
}

export type DriverBridge = VirtualDriverBridge.DriverBridge

local SAMPLE_HZ = 20

local DriveManeuvers = {}

function DriveManeuvers.setupVirtualDriver(car: Model): (DriverBridge?, () -> (), string?)
	return VirtualDriverBridge.setup(car)
end

local function settleOnPad(
	car: Model,
	bridge: DriverBridge,
	padName: string,
	extraHeightM: number?,
	settleSec: number?
)
	bridge.setInput(0, 0, 0, true)
	local targetCf = TestTrackBuilder.computePadCFrame(car, padName, extraHeightM or 0)
	if targetCf ~= nil then
		TestTrackBuilder.placeVehicleOnPad(car, padName, extraHeightM or 0)
		bridge.resetVehicle(targetCf)
	end
	if (settleSec or 0.5) > 0 then
		task.wait(settleSec or 0.5)
	end
	bridge.setInput(0, 0, 0, false)
	if (settleSec or 0.5) > 0 then
		task.wait(0.1)
	end
end

local function makeResult(
	name: string,
	passed: boolean,
	details: string,
	metrics: any
): ManeuverResult
	return { name = name, passed = passed, details = details, metrics = metrics }
end

function DriveManeuvers.restStability(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "DefaultPad", 0, 0.5)
	bridge.setInput(0, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 1.0, SAMPLE_HZ, bridge.readTelemetry)
	local passed = m.distanceMeters < 0.5 and m.minUpY > 0.98
	return makeResult(
		"RestStability",
		passed,
		string.format(
			"dist=%.3fm peak=%.2fkm/h minUpY=%.4f",
			m.distanceMeters,
			m.peakSpeedKmh,
			m.minUpY
		),
		m
	)
end

function DriveManeuvers.straightAcceleration(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "StraightPad", 0)
	bridge.setInput(1, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 3.0, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local passed = m.peakSpeedKmh > 40 and m.distanceMeters > 15 and m.minUpY > 0.95
	return makeResult(
		"StraightAcceleration",
		passed,
		string.format(
			"peak=%.1fkm/h dist=%.1fm rpm=%.0f gear=%d longG=%.2f minUpY=%.3f",
			m.peakSpeedKmh,
			m.distanceMeters,
			m.peakRpm,
			m.maxGear,
			m.peakLongG,
			m.minUpY
		),
		m
	)
end

function DriveManeuvers.stepSteerLeftRight(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "SkidpadPad", 0)
	-- Throttle keeps the car inside the skidpad at full tire drive force.
	bridge.setInput(0.35, 0, -1, false)
	local leftM = TelemetryRecorder.recordManeuver(car, 1.5, SAMPLE_HZ, bridge.readTelemetry)

	bridge.setInput(0.35, 0, 1, false)
	local rightM = TelemetryRecorder.recordManeuver(car, 1.5, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local minUpY = math.min(leftM.minUpY, rightM.minUpY)
	local peakLatG = math.max(leftM.peakLatG, rightM.peakLatG)
	local passed = leftM.yawDeltaDeg < -10
		and rightM.yawDeltaDeg > 10
		and peakLatG > 0.15
		and minUpY > 0.95

	return makeResult(
		"StepSteerLeftRight",
		passed,
		string.format(
			"leftYaw=%.1fdeg rightYaw=%.1fdeg peakLatG=%.2f steer=%.1fdeg minUpY=%.3f",
			leftM.yawDeltaDeg,
			rightM.yawDeltaDeg,
			peakLatG,
			math.max(leftM.peakSteerDeg, rightM.peakSteerDeg),
			minUpY
		),
		{ left = leftM, right = rightM }
	)
end

function DriveManeuvers.brakeAndReverse(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "StraightPad", 0)
	bridge.setInput(1, 0, 0, false)
	local accelM = TelemetryRecorder.recordManeuver(car, 2.0, SAMPLE_HZ, bridge.readTelemetry)

	bridge.setInput(0, 1, 0, false)
	local brakeM = TelemetryRecorder.recordManeuver(car, 2.5, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local minUpY = math.min(accelM.minUpY, brakeM.minUpY)
	local passed = accelM.peakSpeedKmh > 25 and brakeM.minForwardSpeedKmh < -8 and minUpY > 0.95

	return makeResult(
		"BrakeAndReverse",
		passed,
		string.format(
			"accelPeak=%.1fkm/h revPeak=%.1fkm/h decelG=%.2f minUpY=%.3f",
			accelM.peakSpeedKmh,
			brakeM.minForwardSpeedKmh,
			brakeM.peakDecelG,
			minUpY
		),
		{ accel = accelM, brakeReverse = brakeM }
	)
end

function DriveManeuvers.suspensionDrop(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "DropPad", 1.0, 0)
	local m = TelemetryRecorder.recordManeuver(car, 1.8, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local passed = m.minUpY > 0.95 and m.finalVerticalVelMs < 0.5
	return makeResult(
		"SuspensionDrop",
		passed,
		string.format(
			"settledY=%.2fm finalVz=%.3fm/s minUpY=%.3f",
			m.settledY,
			m.finalVerticalVelMs,
			m.minUpY
		),
		m
	)
end

function DriveManeuvers.suspensionBumps(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "BumpPad", 0)
	bridge.setInput(0.75, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 3.0, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local passed = m.distanceMeters > 15 and m.minUpY > 0.90
	return makeResult(
		"SuspensionBumps",
		passed,
		string.format(
			"dist=%.1fm peak=%.1fkm/h minUpY=%.3f",
			m.distanceMeters,
			m.peakSpeedKmh,
			m.minUpY
		),
		m
	)
end

function DriveManeuvers.suspensionSlope(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "Slope15Pad", 0)
	local startY = car:GetPivot().Position.Y * 0.28
	bridge.setInput(1.0, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 3.0, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local climbMeters = m.maxY - startY
	local passed = climbMeters > 1.5 and m.minUpY > 0.85
	return makeResult(
		"SuspensionSlope",
		passed,
		string.format(
			"climb=%.2fm peak=%.1fkm/h minUpY=%.3f",
			climbMeters,
			m.peakSpeedKmh,
			m.minUpY
		),
		m
	)
end

function DriveManeuvers.surfaceGripComparison(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "DryStripPad", 0)
	bridge.setInput(1, 0, 0, false)
	local dryM = TelemetryRecorder.recordManeuver(car, 2.0, SAMPLE_HZ, bridge.readTelemetry)

	settleOnPad(car, bridge, "IceStripPad", 0)
	bridge.setInput(1, 0, 0, false)
	local iceM = TelemetryRecorder.recordManeuver(car, 2.0, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local minUpY = math.min(dryM.minUpY, iceM.minUpY)
	local passed = dryM.peakSpeedKmh > iceM.peakSpeedKmh + 5
		and dryM.distanceMeters > iceM.distanceMeters
		and minUpY > 0.95
	return makeResult(
		"SurfaceGripComparison",
		passed,
		string.format(
			"dryPeak=%.1fkm/h (%.1fm) vs icePeak=%.1fkm/h (%.1fm) minUpY=%.3f",
			dryM.peakSpeedKmh,
			dryM.distanceMeters,
			iceM.peakSpeedKmh,
			iceM.distanceMeters,
			minUpY
		),
		{ dry = dryM, ice = iceM }
	)
end

function DriveManeuvers.brakeAndSteer(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "SkidpadPad", 0)
	bridge.setInput(1, 0, 0, false)
	local accelM = TelemetryRecorder.recordManeuver(car, 1.8, SAMPLE_HZ, bridge.readTelemetry)

	bridge.setInput(0, 1, 1, false)
	local bsM = TelemetryRecorder.recordManeuver(car, 1.5, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local minUpY = math.min(accelM.minUpY, bsM.minUpY)
	local passed = accelM.peakSpeedKmh > 35
		and bsM.yawDeltaDeg > 15
		and bsM.finalSpeedKmh < accelM.finalSpeedKmh * 0.6
		and minUpY > 0.95
	return makeResult(
		"BrakeAndSteer",
		passed,
		string.format(
			"entry=%.1fkm/h final=%.1fkm/h yaw=%.1fdeg decelG=%.2f minUpY=%.3f",
			accelM.finalSpeedKmh,
			bsM.finalSpeedKmh,
			bsM.yawDeltaDeg,
			bsM.peakDecelG,
			minUpY
		),
		{ accel = accelM, brakeSteer = bsM }
	)
end

return table.freeze(DriveManeuvers)
