--!strict
--!native
--!optimize 2

export type BasicSteeringTune = {
	maxSteerDeg: number,
	ackermannFactor: number,
	steerDecaySpeedMs: number,
	minSteerRatio: number,
	steerRatePerSec: number,
	returnRatePerSec: number,
	steerSpeedDecayMs: number,
	minSteerSpeedRatio: number,
}

local Steering = {}

function Steering.computeMaxSteerRad(tune: BasicSteeringTune, speedMs: number): number
	local minRatio = math.clamp(tune.minSteerRatio, 0.05, 1)
	local decaySpan = math.max(tune.steerDecaySpeedMs, 1e-3)
	local decay = 1 - math.clamp(math.abs(speedMs) / decaySpan, 0, 1 - minRatio)
	return math.rad(math.max(tune.maxSteerDeg, 0)) * decay
end

function Steering.stepSteerInput(
	current: number,
	target: number,
	speedMs: number,
	tune: BasicSteeringTune,
	dt: number
): number
	local clampedCurrent = math.clamp(current, -1, 1)
	if dt <= 0 then
		return clampedCurrent
	end

	local clampedTarget = math.clamp(target, -1, 1)
	local minSpeedRatio = math.clamp(tune.minSteerSpeedRatio, 0.05, 1)
	local speedSpan = math.max(tune.steerSpeedDecayMs, 1e-3)
	local speedFactor = 1 - math.clamp(math.abs(speedMs) / speedSpan, 0, 1 - minSpeedRatio)

	local steerRate = math.max(tune.steerRatePerSec, 0) * speedFactor
	local returnRate = math.max(tune.returnRatePerSec, 0) * speedFactor

	if clampedCurrent < clampedTarget then
		local rate = if clampedCurrent < 0 then returnRate else steerRate
		return math.min(clampedTarget, clampedCurrent + rate * dt)
	elseif clampedCurrent > clampedTarget then
		local rate = if clampedCurrent > 0 then returnRate else steerRate
		return math.max(clampedTarget, clampedCurrent - rate * dt)
	end

	return clampedTarget
end

-- Positive angle turns right (+X); inner wheel steers tighter than outer wheel.
function Steering.computeAckermannAngles(
	centerSteerRad: number,
	wheelbaseMeters: number,
	trackWidthMeters: number,
	ackermannFactor: number
): (number, number)
	local absAngle = math.abs(centerSteerRad)
	if
		absAngle < 1e-5
		or wheelbaseMeters <= 1e-3
		or trackWidthMeters <= 0
		or ackermannFactor <= 0
	then
		return centerSteerRad, centerSteerRad
	end

	local turnRadius = wheelbaseMeters / math.tan(absAngle)
	local innerDenom = math.max(turnRadius - 0.5 * trackWidthMeters, 0.25 * wheelbaseMeters)
	local outerDenom = turnRadius + 0.5 * trackWidthMeters

	local innerFull = math.atan(wheelbaseMeters / innerDenom)
	local outerFull = math.atan(wheelbaseMeters / outerDenom)

	local factor = math.clamp(ackermannFactor, 0, 1.5)
	local innerAngle = absAngle + factor * (innerFull - absAngle)
	local outerAngle = absAngle + factor * (outerFull - absAngle)

	if centerSteerRad > 0 then
		return outerAngle, innerAngle
	end
	return -innerAngle, -outerAngle
end

return table.freeze(Steering)
