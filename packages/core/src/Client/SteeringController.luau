--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type WheelRuntime = DriveTypes.WheelRuntime
type VehicleTune = TuneTypes.VehicleTune

local SteeringController = {}

function SteeringController.stepInputs(state: DriveState, tune: VehicleTune, dt: number)
	local deltaTime = dt * 60
	local inp = state.input

	if state.throttleSmoothed <= inp.rawThrottle then
		state.throttleSmoothed =
			math.min(inp.rawThrottle, state.throttleSmoothed + tune.ThrotAccel * deltaTime)
	else
		state.throttleSmoothed =
			math.max(inp.rawThrottle, state.throttleSmoothed - tune.ThrotDecel * deltaTime)
	end

	if state.brakeSmoothed <= inp.rawBrake then
		state.brakeSmoothed =
			math.min(inp.rawBrake, state.brakeSmoothed + tune.BrakeAccel * deltaTime)
	else
		state.brakeSmoothed =
			math.max(inp.rawBrake, state.brakeSmoothed - tune.BrakeDecel * deltaTime)
	end
end

function SteeringController.stepSteering(
	state: DriveState,
	tune: VehicleTune,
	wheels: { WheelRuntime },
	dt: number
): number
	local deltaTime = dt * 60
	local steerOuter = tune.SteerOuter
	local steerInner = tune.SteerInner
	if tune.SteeringType == "Auto" then
		steerOuter = (tune.LockToLock * 180) / tune.SteerRatio
		steerInner = math.min(steerOuter - (steerOuter * (1 - tune.Ackerman)), steerOuter * 1.2)
	end

	local speedKmh = Units.msToKmh(Units.studsToMeters(state.velocity.Magnitude))
	local controller = state.input.lastInputGamepad
		or (tune.MSteerUsesContlr and state.input.mouseSteerActive)
	local baseSteerSpeed = if controller
		then (if tune.ContlrSteerSpeed > 0 then tune.ContlrSteerSpeed else tune.SteerSpeed)
		else tune.SteerSpeed * (1 - math.min(
			speedKmh / tune.SteerSpeedDecay,
			1 - (tune.MinSteerSpeed / 100)
		))
	local baseReturnSpeed = if controller
		then (if tune.ContlrReturnSpeed > 0 then tune.ContlrReturnSpeed else tune.ReturnSpeed)
		else tune.ReturnSpeed * (1 - math.min(
			speedKmh / tune.SteerSpeedDecay,
			1 - (tune.MinSteerSpeed / 100)
		))

	if state.input.mouseSteerActive then
		local localPlayer = Players.LocalPlayer
		local mouse = if localPlayer ~= nil then localPlayer:GetMouse() else nil
		if mouse ~= nil then
			local msWidth = math.max(1, mouse.ViewSizeX * tune.Peripherals.MSteerWidth / 200)
			local mdZone = tune.Peripherals.MSteerDZone / 100
			local mST = (mouse.X - mouse.ViewSizeX / 2) / msWidth
			if math.abs(mST) <= mdZone then
				state.input.steerTarget = 0
			else
				local clamped = math.clamp(math.abs(mST) - mdZone, 0, 1 - mdZone) / (1 - mdZone)
				state.input.steerTarget = (clamped ^ tune.MSteerExp) * math.sign(mST)
			end
		end
	end

	if
		math.abs(state.input.steerTarget) < tune.CSSteerThresh / 100
		and state.csEnabled
		and speedKmh > tune.CSSpeedThresh
	then
		local localVelX = state.centerCFrame:VectorToObjectSpace(state.velocity).X
		state.csAmt = (localVelX / math.max(speedKmh, tune.CSSpeedThresh)) * (tune.CSAmt / 100)
	else
		state.csAmt = 0
	end
	state.csActive = math.abs(state.csAmt) > (tune.CSAmt / 100) * 0.01

	local steerWithCounter = math.clamp(state.input.steerTarget + state.csAmt, -1, 1)
	local smoothing = math.clamp(
		math.abs(steerWithCounter - state.steerCurrent) ^ (1 / math.max(tune.SteerSmoothing, 0.001)),
		0,
		1
	)

	if state.steerCurrent < steerWithCounter then
		local rate = if state.steerCurrent < 0 then baseReturnSpeed else baseSteerSpeed
		state.steerCurrent =
			math.min(steerWithCounter, state.steerCurrent + rate * smoothing * deltaTime)
	else
		local rate = if state.steerCurrent > 0 then baseReturnSpeed else baseSteerSpeed
		state.steerCurrent =
			math.max(steerWithCounter, state.steerCurrent - rate * smoothing * deltaTime)
	end

	local speedStuds = state.velocity.Magnitude
	local sDecay = 1 - math.min(speedKmh / tune.SteerDecay, 1 - (tune.MinSteer / 100))
	local rsDecay = 1 - math.min(speedKmh / tune.RSteerDecay, 1 - (tune.MinSteer / 100))

	local frontAvgAngleDeg = 0
	local frontSteerCount = 0

	for _, data in wheels do
		if data.canSteer == 0 or data.steer == nil then
			continue
		end

		local angleDeg = 0
		local rearFactor = 1
		if data.canSteer == 2 then
			if data.name == "FL" then
				angleDeg = (if state.steerCurrent < 0 then steerInner else steerOuter) * sDecay
			elseif data.name == "FR" then
				angleDeg = (if state.steerCurrent < 0 then steerOuter else steerInner) * sDecay
			elseif data.name == "F" then
				angleDeg = steerInner * sDecay
			elseif data.name == "RL" then
				angleDeg = (if state.steerCurrent < 0 then tune.RSteerInner else tune.RSteerOuter)
					* rsDecay
			elseif data.name == "RR" then
				angleDeg = (if state.steerCurrent < 0 then tune.RSteerOuter else tune.RSteerInner)
					* rsDecay
			elseif data.name == "R" then
				angleDeg = tune.RSteerInner * rsDecay
			end

			if not data.isFront then
				if tune.FWSteer == "Static" then
					rearFactor = -math.max(0, 1 - (speedStuds / tune.RSteerSpeed))
				elseif tune.FWSteer == "Speed" then
					rearFactor = math.min(1, speedStuds / tune.RSteerSpeed)
				elseif tune.FWSteer == "Both" then
					rearFactor = -math.max(-1, 1 - (speedStuds / tune.RSteerSpeed))
				end
			end
		end

		local targetAngleDeg = if data.canSteer == 1
			then 0
			else state.steerCurrent * angleDeg * rearFactor
		if data.isFront then
			frontAvgAngleDeg += targetAngleDeg
			frontSteerCount += 1
		end

		if tune.PowerSteeringType == "New" then
			if data.steerAttach0 ~= nil then
				data.steerAttach0.Orientation = Vector3.new(0, targetAngleDeg, 0)
			end
		elseif data.steer:IsA("BodyGyro") and data.base ~= nil then
			data.steer.CFrame = data.base.CFrame * CFrame.Angles(0, -math.rad(targetAngleDeg), 0)
		end
	end

	if frontSteerCount > 0 then
		return math.rad(frontAvgAngleDeg / frontSteerCount)
	end
	return 0
end

return table.freeze(SteeringController)
