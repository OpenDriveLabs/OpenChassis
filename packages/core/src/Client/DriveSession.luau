--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveStateInit = require("./DriveStateInit")
local DriveTypes = require("./DriveTypes")
local InputController = require("./InputController")
local PowertrainController = require("./PowertrainController")
local Profiler = require("../Shared/Profiler")
local SteeringController = require("./SteeringController")
local TransmissionController = require("./TransmissionController")
local TuneTypes = require("../Shared/TuneTypes")
local Types = require("../Shared/Types")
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
	local runtimes, frontCount, rearCount, maxDia = DriveStateInit.buildWheelRuntimes(rig, tune)
	local state, effectiveTune =
		DriveStateInit.createState(rig, tune, runtimes, frontCount, rearCount, maxDia)

	local weightBrickInst = rig.body:FindFirstChild("#Weight")
	local weightBrick: BasePart = if weightBrickInst ~= nil and weightBrickInst:IsA("BasePart")
		then weightBrickInst
		else rig.driveSeat

	local disconnectInput = InputController.connect(state, effectiveTune)
	local fixedDt = Physics.DEFAULT_TIMESTEP.stepSeconds
	local maxFrameDt = Physics.DEFAULT_TIMESTEP.maxFrameDt
	local maxSubsteps = Physics.DEFAULT_TIMESTEP.maxSubstepsPerFrame
	local simAccum = 0
	local slowAccum = 0
	local lastSteerRad = 0
	local virtualInput: VirtualInput? = nil

	local preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		Profiler.beginScope("LocalVehicleStep")
		simAccum += math.min(dtSim, maxFrameDt)
		slowAccum += math.min(dtSim, maxFrameDt)

		local substeps = 0
		while simAccum >= fixedDt and substeps < maxSubsteps do
			simAccum -= fixedDt
			substeps += 1

			state.velocity = weightBrick.AssemblyLinearVelocity
			state.acceleration = (state.velocity - state.oldVelocity) / fixedDt
			state.oldVelocity = state.velocity
			state.centerCFrame = VehicleRig.computeCenter(rig.wheels)

			if virtualInput ~= nil then
				state.input.rawThrottle = virtualInput.throttle
				state.input.rawBrake = virtualInput.brake
				state.input.steerTarget = virtualInput.steer
				if virtualInput.pBrake ~= nil then
					state.pBrake = virtualInput.pBrake
				end
			end

			PowertrainController.updateWheelMetrics(state, runtimes)
			SteeringController.stepInputs(state, effectiveTune, fixedDt)
			lastSteerRad = SteeringController.stepSteering(state, effectiveTune, runtimes, fixedDt)
			TransmissionController.stepGear(state, effectiveTune, fixedDt)
			PowertrainController.step(state, effectiveTune, runtimes, weightBrick, fixedDt)
		end

		if slowAccum >= 0.125 then
			slowAccum %= 0.125
			TransmissionController.stepAuto(state, effectiveTune)
			if effectiveTune.AutoFlip then
				stepAutoFlip(state, rig, effectiveTune)
			end
			state.globalTemperatureC = (Workspace:GetAttribute("GlobalTemperature") :: number?)
				or 22
		end
		Profiler.endScope("LocalVehicleStep")
	end)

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
			state.throttleSmoothed = 0
			state.throttleOut = 0
			state.brakeSmoothed = 0
			state.brakeOut = 0
			state.steerCurrent = 0
			state.input.rawThrottle = 0
			state.input.rawBrake = 0
			state.input.steerTarget = 0
			state.shifting = false
			state.shiftDirection = 0
			state.shiftTimer = 0
			state.gear = if effectiveTune.AutoShiftVers == "Old" then 1 else 0
			state.rpm = if effectiveTune.AutoStart then effectiveTune.IgnitionRPM else 0
			state.goalRpm = state.rpm
			state.turboBoost = 0
			state.superBoost = 0
			state.velocity = Vector3.zero
			state.oldVelocity = Vector3.zero
			state.acceleration = Vector3.zero
			for _, rt in runtimes do
				table.clear(rt.speedSamples)
				rt.avgRotSpeed = 0
				rt.rotVelocityMag = 0
				rt.wheelVelocityMag = 0
				if rt.av ~= nil then
					rt.av.MotorMaxTorque = 0
					rt.av.AngularVelocity = 0
				end
				if rt.bv ~= nil then
					rt.bv.MotorMaxTorque = 0
				end
			end
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			preSimConn:Disconnect()
			disconnectInput()

			local flip = rig.driveSeat:FindFirstChild("Flip")
			if flip ~= nil then
				if flip:IsA("AlignOrientation") then
					flip.Enabled = false
				elseif flip:IsA("BodyGyro") then
					flip.MaxTorque = Vector3.zero
				end
			end

			local pBrakeBase =
				Units.newtonsToRobloxForce(effectiveTune.PBrakeForce * Units.GRAVITY_EARTH_MS2)
			for _, rt in runtimes do
				if rt.av ~= nil then
					rt.av.MotorMaxTorque = 0
					rt.av.AngularVelocity = 0
				end
				if rt.bv ~= nil then
					local pBrakeTorque = pBrakeBase
						* (
							if rt.isFront
								then effectiveTune.PBrakeBias
								else 1 - effectiveTune.PBrakeBias
						)
					rt.bv.MotorMaxTorque = if effectiveTune.ExitBrake then pBrakeTorque else 0
				end
			end
		end,
	}
end

return table.freeze(DriveSession)
