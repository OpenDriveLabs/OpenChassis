--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Powertrain = Physics.Powertrain
local Units = Physics.Units

local AudioRig = require("./AudioRig")
local DebugOverlay = require("./DebugOverlay")
local DriveStateInit = require("./DriveStateInit")
local DriveTypes = require("./DriveTypes")
local InputController = require("./InputController")
local PluginHost = require("../SDK/PluginHost")
local Profiler = require("../Shared/Profiler")
local SnapshotCodec = require("../Shared/SnapshotCodec")
local SnapshotPublisher = require("./SnapshotPublisher")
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
	getSuspension: () -> SuspensionRuntime.SuspensionState,
	setVirtualInput: (override: VirtualInput?) -> (),
	resetState: () -> (),
	destroy: () -> (),
}

local DriveSession = {}
local sessionSeq = 0
local SNAPSHOT_INTERVAL_SEC = 1 / SnapshotCodec.SEND_HZ

local function fillTelemetry(
	out: TelemetrySnapshot,
	state: DriveState,
	steerRad: number
): TelemetrySnapshot
	out.speedMs = Units.studsToMeters(state.velocity.Magnitude)
	out.engineRpm = state.rpm
	out.gear = state.gear
	out.throttle = state.throttleOut
	out.brake = state.brakeOut
	out.steerAngleRad = steerRad
	out.absActive = state.absActive
	out.tcsActive = state.tcsActive
	out.escActive = state.escActive
	return out
end

local function releaseFlip(seat: BasePart)
	local flip = seat:FindFirstChild("Flip")
	if flip ~= nil and flip:IsA("AlignOrientation") then
		flip.Enabled = false
	elseif flip ~= nil and flip:IsA("BodyGyro") then
		flip.MaxTorque = Vector3.zero
		flip.P = 0
		flip.D = 0
	end
end

local function stepAutoFlip(state: DriveState, rig: ResolvedRig, tune: VehicleTune)
	local seat = rig.driveSeat
	if state.flipDebouncing then
		if os.clock() - state.flipResetClock >= 1.0 then
			releaseFlip(seat)
			state.flipDebouncing = false
			state.flipWaitClock = os.clock()
		end
		return
	end

	if seat.CFrame.UpVector.Y > 0.1 then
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

	local disconnectInput, inputRig = InputController.connect(state, effectiveTune)
	local audioRig = AudioRig.create(weightBrick)
	local slowAccum = 0
	local netAccum = 0
	local entryGraceRemaining = 0.25
	local lastSteerRad = 0
	local virtualInput: VirtualInput? = nil
	local publishSnapshot = SnapshotPublisher.create()
	local telemetryScratch: TelemetrySnapshot = {
		speedMs = 0,
		engineRpm = state.rpm,
		gear = state.gear,
		throttle = 0,
		brake = 0,
		steerAngleRad = 0,
		absActive = false,
		tcsActive = false,
		escActive = false,
	}
	local pluginModifiers: Types.PhysicsModifiers = {
		torqueMultiplier = 1,
		brakeBiasOffset = 0,
		rideHeightOffsetMeters = 0,
		extraForceWorld = nil,
	}
	local pluginHost = PluginHost.create({
		vehicleId = tostring(rig.model:GetAttribute("OpenChassisNetId") or rig.model.Name),
		tuneId = tostring(rig.model:GetAttribute("TuneId") or "Default"),
		model = rig.model,
		telemetry = telemetryScratch,
		inputRig = inputRig,
		audioRig = audioRig,
	})

	local preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		Profiler.beginScope("LocalVehicleStep")
		local fixedDt = math.clamp(dtSim, 1 / 240, 1 / 20)
		state.stepCount += 1
		state.stepDtSim = dtSim
		slowAccum += fixedDt
		netAccum += fixedDt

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

		if pluginHost.getHookCount() > 0 then
			fillTelemetry(telemetryScratch, state, lastSteerRad)
			pluginHost.evaluateModifiers(telemetryScratch, fixedDt, pluginModifiers)
		end

		SuspensionRuntime.step(susState, fixedDt)
		lastSteerRad = VehicleDriveController.step(
			state,
			effectiveTune,
			susState,
			weightBrick,
			fixedDt,
			if pluginHost.getHookCount() > 0 then pluginModifiers else nil
		)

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

		if netAccum >= SNAPSHOT_INTERVAL_SEC then
			netAccum %= SNAPSHOT_INTERVAL_SEC
			publishSnapshot(rig.model, weightBrick, susState, lastSteerRad)
		end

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
		Enum.RenderPriority.Camera.Value - 1,
		function(dtRender: number)
			SuspensionRuntime.updateVisualWheels(susState, dtRender)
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
		getSuspension = function(): SuspensionRuntime.SuspensionState
			return susState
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
			pluginHost.destroy()
			audioRig.destroy()
			disconnectInput()
			debugOverlay.destroy()
			SuspensionRuntime.clearDriveForces(susState)
			releaseFlip(rig.driveSeat)
		end,
	}
end

return table.freeze(DriveSession)
