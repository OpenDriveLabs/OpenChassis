--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local FixedTimestep = Physics.FixedTimestep
local Powertrain = Physics.Powertrain
local Units = Physics.Units

local DebugOverlay = require("./DebugOverlay")
local DriveStateInit = require("./DriveStateInit")
local DriveTypes = require("./DriveTypes")
local InputController = require("./InputController")
local Profiler = require("../Shared/Profiler")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")
local Types = require("../Shared/Types")
local VehicleDriveController = require("./VehicleDriveController")
local VehicleRig = require("../Shared/VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig
type DriveState = DriveTypes.DriveState
type TelemetrySnapshot = Types.TelemetrySnapshot
type VirtualInput = DriveTypes.VirtualInput

export type SessionHandle = {
	getTelemetry: () -> TelemetrySnapshot,
	getState: () -> DriveState,
	setVirtualInput: (override: VirtualInput?) -> (),
	resetState: () -> (),
	destroy: () -> (),
}

local DriveSession = {}
local sessionSeq = 0

local function stepAutoFlip(state: DriveState, rig: ResolvedRig, tune: VehicleTune)
	local seat = rig.driveSeat
	if state.flipDebouncing then
		if os.clock() - state.flipResetClock >= 1.0 then
			local flip = seat:FindFirstChild("Flip")
			if flip ~= nil then
				if flip:IsA("AlignOrientation") then
					flip.Enabled = false
				elseif flip:IsA("BodyGyro") then
					flip.MaxTorque = Vector3.zero
					flip.P = 0
					flip.D = 0
				end
			end
			state.flipDebouncing = false
			state.flipWaitClock = os.clock()
		end
		return
	end

	if (seat.CFrame * CFrame.Angles(math.pi / 2, 0, 0)).LookVector.Y > 0.1 then
		state.flipWaitClock = os.clock()
	elseif os.clock() - state.flipWaitClock >= 3.0 then
		state.flipDebouncing = true
		state.flipResetClock = os.clock()
		local flip = seat:FindFirstChild("Flip")
		if flip ~= nil then
			if tune.FlipType == "New" and flip:IsA("AlignOrientation") then
				flip.Enabled = true
			elseif flip:IsA("BodyGyro") then
				flip.MaxTorque = Vector3.new(10000, 0, 10000)
				flip.P = 3000
				flip.D = 500
			end
		end
	end
end

function DriveSession.create(rig: ResolvedRig, tune: VehicleTune): SessionHandle
	local weightBrickInst = rig.body:FindFirstChild("#Weight")
	local weightBrick: BasePart = if weightBrickInst ~= nil and weightBrickInst:IsA("BasePart")
		then weightBrickInst
		else rig.driveSeat

	local susState = SuspensionRuntime.create(rig, tune, weightBrick)
	SuspensionRuntime.syncInitial(susState)
	local state, effectiveTune = DriveStateInit.createState(rig, tune, susState.corners)
	local debugOverlay = DebugOverlay.create(rig.model, #susState.corners)

	local disconnectInput = InputController.connect(state, effectiveTune)
	local stepConfig = Physics.DEFAULT_TIMESTEP
	local timestep = FixedTimestep.create()
	local slowAccum = 0
	local entryGraceRemaining = 0.25
	local lastSteerRad = 0
	local virtualInput: VirtualInput? = nil

	local preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		Profiler.beginScope("LocalVehicleStep")
		slowAccum += math.min(dtSim, stepConfig.maxFrameDt)

		FixedTimestep.advance(timestep, stepConfig, dtSim, function(fixedDt: number)
			state.velocity = weightBrick.AssemblyLinearVelocity
			state.acceleration = (state.velocity - state.oldVelocity) / fixedDt
			state.oldVelocity = state.velocity
			state.centerCFrame = weightBrick.CFrame

			if virtualInput ~= nil then
				state.input.rawThrottle = virtualInput.throttle
				state.input.rawBrake = virtualInput.brake
				state.input.steerTarget = virtualInput.steer
				if virtualInput.pBrake ~= nil then
					state.pBrake = virtualInput.pBrake
				end
			end

			SuspensionRuntime.step(susState, fixedDt)
			lastSteerRad =
				VehicleDriveController.step(state, effectiveTune, susState, weightBrick, fixedDt)

			if entryGraceRemaining > 0 then
				entryGraceRemaining -= fixedDt
				if
					virtualInput == nil
					and state.input.rawThrottle == 0
					and state.input.rawBrake == 0
					and Units.studsToMeters(weightBrick.AssemblyLinearVelocity.Magnitude) < 0.8
				then
					SuspensionRuntime.stepParkedDamping(susState, fixedDt)
				end
			end
		end)

		if slowAccum >= 0.125 then
			slowAccum %= 0.125
			if effectiveTune.AutoFlip then
				stepAutoFlip(state, rig, effectiveTune)
			end
		end
		Profiler.endScope("LocalVehicleStep")
	end)

	sessionSeq += 1
	local renderStepName = "OpenChassisDriveSession_" .. tostring(sessionSeq)
	RunService:BindToRenderStep(
		renderStepName,
		Enum.RenderPriority.Character.Value,
		function(dtRender: number)
			SuspensionRuntime.updateVisualWheels(susState, timestep.alpha, dtRender)
			debugOverlay.update(susState)
		end
	)

	local destroyed = false
	return {
		getTelemetry = function(): TelemetrySnapshot
			return {
				speedMs = Units.studsToMeters(state.velocity.Magnitude),
				engineRpm = state.rpm,
				gear = state.gear,
				throttle = state.throttleOut,
				brake = state.brakeOut,
				steerAngleRad = lastSteerRad,
				absActive = state.absActive,
				tcsActive = state.tcsActive,
				escActive = state.escActive,
			}
		end,
		getState = function(): DriveState
			return state
		end,
		setVirtualInput = function(override: VirtualInput?)
			virtualInput = override
			if override == nil then
				state.input.rawThrottle = 0
				state.input.rawBrake = 0
				state.input.steerTarget = 0
			end
		end,
		resetState = function()
			FixedTimestep.reset(timestep)
			SuspensionRuntime.reset(susState)
			SuspensionRuntime.syncInitial(susState)
			entryGraceRemaining = 0
			Powertrain.resetState(state.powertrain, effectiveTune.BasicPowertrain)
			state.throttleOut = 0
			state.brakeOut = 0
			state.steerCurrent = 0
			state.clutchPressing = false
			state.playerClutch = false
			state.pBrake = false
			state.input.rawThrottle = 0
			state.input.rawBrake = 0
			state.input.steerTarget = 0
			state.input.shiftUpQueued = false
			state.input.shiftDownQueued = false
			state.shifting = false
			state.gear = state.powertrain.gear
			state.rpm = state.powertrain.rpm
			state.currentRatio = state.powertrain.currentRatio
			state.torqueTotal = state.powertrain.torqueNm
			state.outTorque = 0
			state.boostBar = 0
			state.absActive = false
			state.tcsActive = false
			state.escActive = false
			state.velocity = Vector3.zero
			state.oldVelocity = Vector3.zero
			state.acceleration = Vector3.zero
			lastSteerRad = 0
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			preSimConn:Disconnect()
			pcall(function()
				RunService:UnbindFromRenderStep(renderStepName)
			end)
			disconnectInput()
			debugOverlay.destroy()

			local flip = rig.driveSeat:FindFirstChild("Flip")
			if flip ~= nil then
				if flip:IsA("AlignOrientation") then
					flip.Enabled = false
				elseif flip:IsA("BodyGyro") then
					flip.MaxTorque = Vector3.zero
				end
			end
		end,
	}
end

return table.freeze(DriveSession)
