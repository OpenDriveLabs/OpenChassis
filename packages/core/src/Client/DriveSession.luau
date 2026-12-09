--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Powertrain = Physics.Powertrain
local Units = Physics.Units

local DebugOverlay = require("./DebugOverlay")
local DriveStateInit = require("./DriveStateInit")
local DriveTypes = require("./DriveTypes")
local InputController = require("./InputController")
local Profiler = require("../Shared/Profiler")
local SnapshotCodec = require("../Shared/SnapshotCodec")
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
local SNAPSHOT_INTERVAL_SEC = 1 / SnapshotCodec.SEND_HZ

local function resolveSnapshotRemote(): UnreliableRemoteEvent?
	local root = ReplicatedStorage:FindFirstChild("OpenChassis")
	local remotes = if root ~= nil then root:FindFirstChild("Remotes") else nil
	local ev = if remotes ~= nil then remotes:FindFirstChild("VehicleSnapshot") else nil
	return if ev ~= nil and ev:IsA("UnreliableRemoteEvent") then ev else nil
end

local function packWheelTravelRatio(
	corners: { SuspensionRuntime.WheelCornerState },
	index: number
): number
	local corner = corners[index]
	if corner == nil then
		return 0
	end
	return math.clamp(corner.currTravelMeters / math.max(corner.tune.restLengthMeters, 0.01), 0, 1)
end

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

	local disconnectInput = InputController.connect(state, effectiveTune)
	local slowAccum = 0
	local netAccum = 0
	local entryGraceRemaining = 0.25
	local lastSteerRad = 0
	local virtualInput: VirtualInput? = nil
	local txBuf = buffer.create(SnapshotCodec.PACKET_SIZE)
	local txSnap = SnapshotCodec.createSnapshot()
	local txRemote = resolveSnapshotRemote()

	local preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		Profiler.beginScope("LocalVehicleStep")
		local fixedDt = math.clamp(dtSim, 1 / 240, 1 / 20)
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

		if netAccum >= SNAPSHOT_INTERVAL_SEC then
			netAccum %= SNAPSHOT_INTERVAL_SEC
			local netIdAttr = rig.model:GetAttribute("OpenChassisNetId")
			local netId = if typeof(netIdAttr) == "number" then math.floor(netIdAttr) else 0
			if txRemote == nil then
				txRemote = resolveSnapshotRemote()
			end
			if netId > 0 and txRemote ~= nil then
				local cf = weightBrick.CFrame
				local vel = weightBrick.AssemblyLinearVelocity
				local px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
				local qx, qy, qz, qw =
					SnapshotCodec.matrixToQuat(r00, r01, r02, r10, r11, r12, r20, r21, r22)
				local corners = susState.corners
				local omegaSum = 0
				for _, corner in corners do
					omegaSum += corner.wheelOmegaRadSec
				end
				txSnap.netId = netId
				txSnap.serverTime = Workspace:GetServerTimeNow()
				txSnap.px, txSnap.py, txSnap.pz = px, py, pz
				txSnap.qx, txSnap.qy, txSnap.qz, txSnap.qw = qx, qy, qz, qw
				txSnap.vx, txSnap.vy, txSnap.vz = vel.X, vel.Y, vel.Z
				txSnap.steerRad = lastSteerRad
				txSnap.wheelOmegaRadSec = if #corners > 0 then omegaSum / #corners else 0
				txSnap.travel0 = packWheelTravelRatio(corners, 1)
				txSnap.travel1 = packWheelTravelRatio(corners, 2)
				txSnap.travel2 = packWheelTravelRatio(corners, 3)
				txSnap.travel3 = packWheelTravelRatio(corners, 4)
				SnapshotCodec.encodeInto(txBuf, 0, txSnap)
				txRemote:FireServer(txBuf)
			end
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
			disconnectInput()
			debugOverlay.destroy()
			SuspensionRuntime.clearDriveForces(susState)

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
