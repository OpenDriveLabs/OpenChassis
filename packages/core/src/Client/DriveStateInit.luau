--!strict

local Workspace = game:GetService("Workspace")

local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig
type DriveState = DriveTypes.DriveState
type WheelRuntime = DriveTypes.WheelRuntime

local DriveStateInit = {}

function DriveStateInit.buildWheelRuntimes(
	rig: ResolvedRig,
	tune: VehicleTune
): ({ WheelRuntime }, number, number, number)
	local runtimes: { WheelRuntime } = {}
	local byName: { [string]: WheelRuntime } = {}
	local frontCount = 0
	local rearCount = 0
	local maxDia = 0

	for _, wheel in rig.wheels do
		local isFront = VehicleRig.isFrontWheelName(wheel.Name)
		local driven = ((tune.Config == "FWD" or tune.Config == "AWD") and isFront)
			or ((tune.Config == "RWD" or tune.Config == "AWD") and not isFront)

		if isFront then
			frontCount += 1
		else
			rearCount += 1
		end
		maxDia = math.max(maxDia, wheel.Size.Y)

		local arm = wheel:FindFirstChild("Arm")
		local base = wheel:FindFirstChild("Base")
		local steer = if arm ~= nil then arm:FindFirstChild("Steer") else nil
		local steerAttach0: Attachment? = if tune.PowerSteeringType == "New"
				and steer ~= nil
				and steer:IsA("AlignOrientation")
			then steer.Attachment0
			else nil

		local avInst = wheel:FindFirstChild("#AV")
		local bvInst = wheel:FindFirstChild("#BV")
		local canSteer = if arm ~= nil and steer ~= nil
			then (if wheel:GetAttribute("SteerDisabled") then 1 else 2)
			else 0

		local rt: WheelRuntime = {
			part = wheel,
			name = wheel.Name,
			isFront = isFront,
			driven = driven,
			canSteer = canSteer,
			oppositeWheel = nil,
			size = wheel.Size,
			base = if base ~= nil and base:IsA("BasePart") then base else nil,
			arm = if arm ~= nil and arm:IsA("BasePart") then arm else nil,
			steer = steer,
			steerAttach0 = steerAttach0,
			av = if avInst ~= nil and avInst:IsA("HingeConstraint") then avInst else nil,
			bv = if bvInst ~= nil and bvInst:IsA("HingeConstraint") then bvInst else nil,
			speedSamples = {},
			avgRotSpeed = 0,
			rotVelocityMag = 0,
			wheelVelocityMag = 0,
			tcsRatio = 0,
			absRatio = 0,
			escRatio = 0,
		}
		byName[wheel.Name] = rt
		table.insert(runtimes, rt)
	end

	if byName["FL"] ~= nil and byName["FR"] ~= nil then
		byName["FL"].oppositeWheel = byName["FR"]
		byName["FR"].oppositeWheel = byName["FL"]
	end
	if byName["RL"] ~= nil and byName["RR"] ~= nil then
		byName["RL"].oppositeWheel = byName["RR"]
		byName["RR"].oppositeWheel = byName["RL"]
	end

	return runtimes, frontCount, rearCount, math.max(maxDia, 0.01)
end

function DriveStateInit.createState(
	rig: ResolvedRig,
	tune: VehicleTune,
	runtimes: { WheelRuntime },
	frontCount: number,
	rearCount: number,
	maxDia: number
): (DriveState, VehicleTune)
	local parkEnabled = tune.Ratios[1] == 0
	local parkOffset = if parkEnabled then 1 else 0
	local startGear = if parkOffset == 1 then -2 else 0
	local drivenCount = 0
	for _, rt in runtimes do
		if rt.driven then
			drivenCount += 1
		end
	end

	local effectiveTune = tune
	if not tune.Engine and tune.Electric then
		local patched = table.clone(tune)
		patched.Redline = tune.E_Redline
		patched.ShiftRPM = tune.E_Redline
		patched.Turbochargers = 0
		patched.Superchargers = 0
		patched.Clutch = false
		patched.IdleRPM = 0
		patched.IdleThrottle = 0
		patched.ClutchType = "Clutch"
		patched.AutoShiftType = "DCT"
		effectiveTune = patched
	end

	local state: DriveState = {
		isOn = effectiveTune.AutoStart and (effectiveTune.Engine or effectiveTune.Electric),
		starting = false,
		autoClutch = true,
		parkingGearEnabled = parkEnabled,
		parkingGearOffset = parkOffset,
		throttleSmoothed = 0,
		throttleOut = 0,
		brakeSmoothed = 0,
		brakeOut = 0,
		steerCurrent = 0,
		clutchValue = 0,
		clutchPressing = false,
		playerClutch = false,
		clutchKick = 0,
		clutchModulate = 0,
		stallOk = false,
		ignitionStartClock = os.clock(),
		gear = startGear,
		transMode = effectiveTune.TransModes[1],
		currentRatio = effectiveTune.Ratios[startGear + 2 + parkOffset] or 0,
		cvtRatio = 0,
		shifting = false,
		shiftDirection = 0,
		shiftTimer = 0,
		revLimiting = false,
		rpm = if effectiveTune.AutoStart then effectiveTune.IgnitionRPM else 0,
		goalRpm = 0,
		torqueTotal = 0,
		hpTotal = 0,
		turboBoost = 0,
		superBoost = 0,
		flywheelEnergy = 0,
		outTorque = 0,
		speedLimitRadSec = 0,
		pBrake = false,
		tcsEnabled = effectiveTune.TCSEnabled,
		tcsActive = false,
		absEnabled = effectiveTune.ABSEnabled,
		absActive = false,
		escEnabled = effectiveTune.ESCEnabled and effectiveTune.TCSEnabled,
		escActive = false,
		csEnabled = effectiveTune.CSEnabled,
		csActive = false,
		csAmt = 0,
		velocity = Vector3.zero,
		oldVelocity = Vector3.zero,
		acceleration = Vector3.zero,
		centerCFrame = VehicleRig.computeCenter(rig.wheels),
		avgWheelSpeed = 0,
		driveWheelSpeed = 0,
		maxWheelSpin = 0,
		wheelDiameter = maxDia,
		wheelDiameterRatio = maxDia * math.pi / 60,
		frontWheelCount = frontCount,
		rearWheelCount = rearCount,
		drivenWheelCount = drivenCount,
		flipWaitClock = os.clock(),
		flipDebouncing = false,
		flipResetClock = os.clock(),
		initialAutoShiftVers = effectiveTune.AutoShiftVers,
		globalTemperatureC = (Workspace:GetAttribute("GlobalTemperature") :: number?) or 22,
		input = {
			rawThrottle = 0,
			rawBrake = 0,
			steerTarget = 0,
			steerLeftHeld = false,
			steerRightHeld = false,
			mouseSteerActive = false,
			lastInputGamepad = false,
			lastInputMobile = false,
			clutchHeld = false,
			shiftUpQueued = false,
			shiftDownQueued = false,
		},
	}

	return state, effectiveTune
end

return table.freeze(DriveStateInit)
