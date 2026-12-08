--!strict

local Workspace = game:GetService("Workspace")

local DriveTypes = require("./DriveTypes")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type VehicleTune = TuneTypes.VehicleTune
type ResolvedRig = VehicleRig.ResolvedRig
type DriveState = DriveTypes.DriveState
type WheelCornerState = SuspensionRuntime.WheelCornerState

local DriveStateInit = {}

function DriveStateInit.createState(
	rig: ResolvedRig,
	tune: VehicleTune,
	corners: { WheelCornerState }
): (DriveState, VehicleTune)
	local frontCount = 0
	local rearCount = 0
	local drivenCount = 0
	local maxDia = 0
	for _, corner in corners do
		if corner.isFront then
			frontCount += 1
		else
			rearCount += 1
		end
		if corner.driven then
			drivenCount += 1
		end
		maxDia = math.max(maxDia, corner.part.Size.Y)
	end
	maxDia = math.max(maxDia, 0.01)

	local parkEnabled = tune.Ratios[1] == 0
	local parkOffset = if parkEnabled then 1 else 0
	local startGear = if tune.AutoShiftVers == "Old" and tune.TransModes[1] == "Auto"
		then 1
		elseif parkOffset == 1 then -2
		else 0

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
