--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

export type ManeuverMetrics = {
	samples: number,
	distanceMeters: number,
	peakSpeedKmh: number,
	finalSpeedKmh: number,
	minForwardSpeedKmh: number,
	peakLongG: number,
	peakDecelG: number,
	peakLatG: number,
	yawDeltaDeg: number,
	minUpY: number,
	peakRpm: number,
	maxGear: number,
	peakSteerDeg: number,
	finalVerticalVelMs: number,
	settledY: number,
	maxY: number,
}

local TelemetryRecorder = {}

function TelemetryRecorder.recordManeuver(
	car: Model,
	durationSec: number,
	sampleHz: number,
	readClientTelemetry: (() -> any)?
): ManeuverMetrics
	local seat = car:FindFirstChild("DriveSeat") :: VehicleSeat
	local body = car:FindFirstChild("Body")
	local weightInst = if body ~= nil then body:FindFirstChild("#Weight") else nil
	local refPart: BasePart = if weightInst ~= nil and weightInst:IsA("BasePart")
		then weightInst
		else seat

	local wheels = car:FindFirstChild("Wheels")
	local fl = if wheels ~= nil then wheels:FindFirstChild("FL") else nil
	local flBase = if fl ~= nil then fl:FindFirstChild("Base") else nil
	local flRotate = if flBase ~= nil then flBase:FindFirstChild("Rotate") else nil

	local stepDt = 1 / sampleHz
	local steps = math.max(1, math.floor(durationSec * sampleHz + 0.5))

	local prevPos = refPart.Position
	local prevVelMs = Units.studsToMeters(refPart.AssemblyLinearVelocity.Magnitude)
	local prevLook = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)
	if prevLook.Magnitude > 1e-4 then
		prevLook = prevLook.Unit
	else
		prevLook = Vector3.new(0, 0, -1)
	end
	local prevRight = Vector3.new(seat.CFrame.RightVector.X, 0, seat.CFrame.RightVector.Z)
	if prevRight.Magnitude > 1e-4 then
		prevRight = prevRight.Unit
	else
		prevRight = Vector3.new(1, 0, 0)
	end

	local distanceStuds = 0
	local peakSpeedKmh = 0
	local finalSpeedKmh = 0
	local minForwardSpeedKmh = math.huge
	local peakLongG = 0
	local peakDecelG = 0
	local peakLatG = 0
	local yawDeltaRad = 0
	local minUpY = 1
	local peakRpm = 0
	local maxGear = -2
	local peakSteerDeg = 0
	local finalVerticalVelMs = 0
	local settledY = 0
	local maxY = Units.studsToMeters(prevPos.Y)
	local prevHorizVel =
		Vector3.new(refPart.AssemblyLinearVelocity.X, 0, refPart.AssemblyLinearVelocity.Z)

	for i = 1, steps do
		local actualDt = task.wait(stepDt)
		local dt = math.max(actualDt, 1e-4)

		local pos = refPart.Position
		distanceStuds += (pos - prevPos).Magnitude
		prevPos = pos

		local velStuds = refPart.AssemblyLinearVelocity
		local speedMs = Units.studsToMeters(velStuds.Magnitude)
		local speedKmh = Units.msToKmh(speedMs)
		local forwardSpeedKmh =
			Units.msToKmh(Units.studsToMeters(velStuds:Dot(seat.CFrame.LookVector)))

		peakSpeedKmh = math.max(peakSpeedKmh, speedKmh)
		finalSpeedKmh = speedKmh
		minForwardSpeedKmh = math.min(minForwardSpeedKmh, forwardSpeedKmh)
		finalVerticalVelMs = math.abs(Units.studsToMeters(velStuds.Y))
		settledY = Units.studsToMeters(pos.Y)
		maxY = math.max(maxY, settledY)

		local accelWorldMs2 = (velStuds - prevHorizVel) * Units.METERS_PER_STUD / dt
		prevHorizVel = velStuds
		local longG = accelWorldMs2:Dot(seat.CFrame.LookVector) / Units.GRAVITY_EARTH_MS2
		local latG = math.abs(accelWorldMs2:Dot(seat.CFrame.RightVector)) / Units.GRAVITY_EARTH_MS2
		peakLongG = math.max(peakLongG, longG)
		peakDecelG = math.max(peakDecelG, -longG)
		peakLatG = math.max(peakLatG, latG)
		prevVelMs = speedMs

		minUpY = math.min(minUpY, seat.CFrame.UpVector.Y)

		local curLook = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)
		if curLook.Magnitude > 1e-4 then
			curLook = curLook.Unit
			yawDeltaRad += math.atan2(prevRight:Dot(curLook), prevLook:Dot(curLook))
			prevLook = curLook
			local curRight = Vector3.new(seat.CFrame.RightVector.X, 0, seat.CFrame.RightVector.Z)
			if curRight.Magnitude > 1e-4 then
				prevRight = curRight.Unit
			end
		end

		if flRotate ~= nil and flRotate:IsA("HingeConstraint") then
			peakSteerDeg = math.max(peakSteerDeg, math.abs(flRotate.CurrentAngle))
		end

		if readClientTelemetry ~= nil and (i % 4 == 0 or i == steps) then
			local ok, res = pcall(readClientTelemetry)
			if ok and typeof(res) == "table" and typeof(res.telemetry) == "table" then
				local t = res.telemetry :: { [string]: any }
				if typeof(t.engineRpm) == "number" then
					peakRpm = math.max(peakRpm, t.engineRpm)
				end
				if typeof(t.gear) == "number" then
					maxGear = math.max(maxGear, t.gear)
				end
				if typeof(t.steerAngleRad) == "number" then
					peakSteerDeg = math.max(peakSteerDeg, math.abs(math.deg(t.steerAngleRad)))
				end
			end
		end
	end

	local _ = prevVelMs

	return {
		samples = steps,
		distanceMeters = Units.studsToMeters(distanceStuds),
		peakSpeedKmh = peakSpeedKmh,
		finalSpeedKmh = finalSpeedKmh,
		minForwardSpeedKmh = if minForwardSpeedKmh == math.huge then 0 else minForwardSpeedKmh,
		peakLongG = peakLongG,
		peakDecelG = peakDecelG,
		peakLatG = peakLatG,
		yawDeltaDeg = math.deg(yawDeltaRad),
		minUpY = minUpY,
		peakRpm = peakRpm,
		maxGear = maxGear,
		peakSteerDeg = peakSteerDeg,
		finalVerticalVelMs = finalVerticalVelMs,
		settledY = settledY,
		maxY = maxY,
	}
end

return table.freeze(TelemetryRecorder)
