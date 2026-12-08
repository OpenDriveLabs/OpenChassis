--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TelemetryRecorder = require(script.Parent.TelemetryRecorder)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

export type ManeuverResult = {
	name: string,
	passed: boolean,
	details: string,
	metrics: { [string]: any }?,
}

export type DriverBridge = {
	setInput: (throttle: number, brake: number, steer: number, pBrake: boolean?) -> (),
	clearInput: () -> (),
	resetVehicle: (targetCf: CFrame?) -> (),
	readTelemetry: () -> any,
}

local SAMPLE_HZ = 20

local DriveManeuvers = {}

function DriveManeuvers.setupVirtualDriver(car: Model): (DriverBridge?, () -> (), string?)
	local deadline = os.clock() + 10
	while car:GetAttribute("OpenChassisInitialized") ~= true and os.clock() < deadline do
		task.wait(0.05)
	end
	if car:GetAttribute("OpenChassisInitialized") ~= true then
		return nil, function() end, "Timed out waiting for DemoCar initialization"
	end

	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local character = player.Character or player.CharacterAdded:Wait()
	while
		not character:IsDescendantOf(game:GetService("Workspace")) and os.clock() < deadline + 5
	do
		task.wait(0.05)
	end
	local humanoid = character:WaitForChild("Humanoid", 5)
	local seat = car:FindFirstChild("DriveSeat")
	if
		humanoid == nil
		or not humanoid:IsA("Humanoid")
		or seat == nil
		or not seat:IsA("VehicleSeat")
	then
		return nil, function() end, "Missing Humanoid or DriveSeat for VirtualDriver"
	end

	local folder = Instance.new("Folder")
	folder.Name = "OpenChassisDriveBench"
	local inputEvent = Instance.new("RemoteEvent")
	inputEvent.Name = "SetInput"
	inputEvent.Parent = folder
	local telemetryFn = Instance.new("RemoteFunction")
	telemetryFn.Name = "GetTelemetry"
	telemetryFn.Parent = folder
	local resetFn = Instance.new("RemoteFunction")
	resetFn.Name = "ResetVehicle"
	resetFn.Parent = folder
	folder.Parent = ReplicatedStorage

	local sessionReady = false
	local lastDiag = "none"
	local readyDeadline = os.clock() + 8
	while os.clock() < readyDeadline do
		if seat.Occupant ~= humanoid then
			seat:Sit(humanoid)
		end
		local ok, res = pcall(function()
			return telemetryFn:InvokeClient(player)
		end)
		if ok and typeof(res) == "table" then
			lastDiag = string.format(
				"clientRun=%s reg=%s sess=%s occ=%s",
				tostring(res.clientRunning),
				tostring(res.registryCount),
				tostring(res.sessionActive),
				tostring(seat.Occupant == humanoid)
			)
			if res.sessionActive == true then
				sessionReady = true
				break
			end
		else
			lastDiag = "invokeErr:" .. tostring(res)
		end
		task.wait(0.1)
	end
	if not sessionReady then
		folder:Destroy()
		return nil, function() end, "Timed out waiting for client DriveSession (" .. lastDiag .. ")"
	end

	local bridge: DriverBridge = {
		setInput = function(throttle: number, brake: number, steer: number, pBrake: boolean?)
			inputEvent:FireClient(player, {
				throttle = throttle,
				brake = brake,
				steer = steer,
				pBrake = pBrake,
			})
		end,
		clearInput = function()
			inputEvent:FireClient(player, nil)
		end,
		resetVehicle = function(targetCf: CFrame?)
			pcall(function()
				resetFn:InvokeClient(player, targetCf)
			end)
		end,
		readTelemetry = function(): any
			return telemetryFn:InvokeClient(player)
		end,
	}
	return bridge, function()
		bridge.clearInput()
		folder:Destroy()
	end, nil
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

function DriveManeuvers.restStability(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "DefaultPad", 0, 0.5)
	bridge.setInput(0, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 1.0, SAMPLE_HZ, bridge.readTelemetry)
	local passed = m.distanceMeters < 0.5 and m.minUpY > 0.98
	return {
		name = "RestStability",
		passed = passed,
		details = string.format(
			"dist=%.3fm peak=%.2fkm/h minUpY=%.4f",
			m.distanceMeters,
			m.peakSpeedKmh,
			m.minUpY
		),
		metrics = m :: any,
	}
end

function DriveManeuvers.straightAcceleration(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "StraightPad", 0)
	bridge.setInput(1, 0, 0, false)
	local m = TelemetryRecorder.recordManeuver(car, 3.0, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local passed = m.peakSpeedKmh > 40 and m.distanceMeters > 15 and m.minUpY > 0.95
	return {
		name = "StraightAcceleration",
		passed = passed,
		details = string.format(
			"peak=%.1fkm/h dist=%.1fm rpm=%.0f gear=%d longG=%.2f minUpY=%.3f",
			m.peakSpeedKmh,
			m.distanceMeters,
			m.peakRpm,
			m.maxGear,
			m.peakLongG,
			m.minUpY
		),
		metrics = m :: any,
	}
end

function DriveManeuvers.stepSteerLeftRight(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "SkidpadPad", 0)
	bridge.setInput(0.65, 0, -1, false)
	local leftM = TelemetryRecorder.recordManeuver(car, 1.5, SAMPLE_HZ, bridge.readTelemetry)

	bridge.setInput(0.65, 0, 1, false)
	local rightM = TelemetryRecorder.recordManeuver(car, 1.5, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local minUpY = math.min(leftM.minUpY, rightM.minUpY)
	local peakLatG = math.max(leftM.peakLatG, rightM.peakLatG)
	local passed = leftM.yawDeltaDeg < -10
		and rightM.yawDeltaDeg > 10
		and peakLatG > 0.15
		and minUpY > 0.95

	return {
		name = "StepSteerLeftRight",
		passed = passed,
		details = string.format(
			"leftYaw=%.1fdeg rightYaw=%.1fdeg peakLatG=%.2f steer=%.1fdeg minUpY=%.3f",
			leftM.yawDeltaDeg,
			rightM.yawDeltaDeg,
			peakLatG,
			math.max(leftM.peakSteerDeg, rightM.peakSteerDeg),
			minUpY
		),
		metrics = { left = leftM, right = rightM },
	}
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

	return {
		name = "BrakeAndReverse",
		passed = passed,
		details = string.format(
			"accelPeak=%.1fkm/h revPeak=%.1fkm/h decelG=%.2f minUpY=%.3f",
			accelM.peakSpeedKmh,
			brakeM.minForwardSpeedKmh,
			brakeM.peakDecelG,
			minUpY
		),
		metrics = { accel = accelM, brakeReverse = brakeM },
	}
end

function DriveManeuvers.suspensionDrop(car: Model, bridge: DriverBridge): ManeuverResult
	settleOnPad(car, bridge, "DropPad", 1.0, 0)
	local m = TelemetryRecorder.recordManeuver(car, 1.8, SAMPLE_HZ, bridge.readTelemetry)
	bridge.clearInput()

	local passed = m.minUpY > 0.95 and m.finalVerticalVelMs < 0.5
	return {
		name = "SuspensionDrop",
		passed = passed,
		details = string.format(
			"settledY=%.2fm finalVz=%.3fm/s minUpY=%.3f",
			m.settledY,
			m.finalVerticalVelMs,
			m.minUpY
		),
		metrics = m :: any,
	}
end

return table.freeze(DriveManeuvers)
