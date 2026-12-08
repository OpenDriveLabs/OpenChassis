--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local ClutchController = require("./ClutchController")
local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune

local EngineController = {}

local function torqueCurveBlend(
	m: number,
	n: number,
	p: number,
	q: number,
	maxVal: number,
	b: number,
	x: number
): number
	local denom = b ^ p - b ^ m
	if math.abs(denom) < 1e-9 then
		return math.clamp(maxVal - n, 0, maxVal)
	end
	return math.clamp(maxVal - ((q - n) / denom * (b ^ x - b ^ m) + n), 0, maxVal)
end

function EngineController.updateRpmAndClutch(
	state: DriveState,
	tune: VehicleTune,
	deltaTime: number,
	fFDr: number
)
	local wheelRpm = state.driveWheelSpeed * state.currentRatio * fFDr
	state.flywheelEnergy = math.max((state.rpm - wheelRpm) * tune.DumpMult, 0)
		* (1 - state.clutchValue)
		* Units.LBFT_TO_NM
		* Units.TORQUE_NM_TO_ROBLOX

	local goalMax = tune.Redline
	if state.shifting and state.shiftDirection == 1 then
		state.throttleOut = tune.IdleThrottle / 100
	elseif state.shifting and state.shiftDirection == -1 then
		state.throttleOut = tune.ShiftThrot / 100
	elseif tune.AutoShiftVers == "Old" and state.gear == -1 and state.transMode == "Auto" then
		state.throttleOut = state.brakeSmoothed
	else
		state.throttleOut = math.max(state.throttleSmoothed, tune.IdleThrottle / 100)
	end

	state.brakeOut = if tune.AutoShiftVers == "Old"
			and state.gear == -1
			and state.transMode == "Auto"
		then state.throttleSmoothed
		else state.brakeSmoothed

	if not state.isOn then
		state.ignitionStartClock = os.clock()
		if state.autoClutch then
			state.clutchValue = 1
		end
		state.throttleOut = 0
	end

	local inNeutralOrPark = state.gear == 0 or (state.parkingGearEnabled and state.gear == -2)
	if
		((state.clutchPressing and inNeutralOrPark) or (state.playerClutch and state.gear ~= 0))
		and tune.NeutralLimit
	then
		if (inNeutralOrPark and not tune.LimitClutch) or tune.LimitClutch then
			goalMax = tune.NeutralRevRPM
		end
	end

	if state.rpm >= tune.Redline then
		state.revLimiting = true
	elseif state.rpm < goalMax - tune.RevBounce then
		state.revLimiting = false
	end
	if state.revLimiting then
		state.throttleOut = tune.IdleThrottle / 100
	end

	local speedKmh = Units.msToKmh(Units.studsToMeters(state.velocity.Magnitude))
	local speedLimitKmh = if state.gear < 0 then tune.ReverseSpeed else tune.SpeedLimit
	if speedLimitKmh > 0 then
		local tClamp = math.clamp(
			(speedKmh - (speedLimitKmh - tune.SLimitGradient)) / tune.SLimitGradient,
			0,
			1
		)
		state.throttleOut =
			math.min(state.throttleOut, math.max(1 - tClamp, tune.IdleThrottle / 100))
		if tune.SLimitBrake then
			state.brakeOut = math.max(
				state.brakeOut,
				math.clamp((speedKmh - speedLimitKmh) / tune.SLimitGradient, 0, 1)
			)
		end
	end

	local idleCeiling = tune.IdleRPM + tune.IdlePadding
	if state.rpm < idleCeiling and state.isOn then
		state.throttleOut = math.max(
			state.throttleOut,
			math.clamp((idleCeiling - state.rpm) / math.max(tune.IdleDamping, 1), 0, 1)
		)
	end

	if (tune.Engine or tune.Electric) and not state.starting then
		local rpmDecayRatio = math.clamp(
			math.max(state.rpm - tune.IdleRPM, 0) / math.max(tune.Redline - tune.IdleRPM, 1),
			0,
			1
		)
		state.goalRpm = math.clamp(
			state.rpm
				- tune.RevDecay * deltaTime
				+ tune.RevAccel * state.throttleOut * deltaTime
				- rpmDecayRatio * tune.RevDecayRPM * deltaTime,
			0,
			goalMax
		)
	end

	if state.starting then
		state.goalRpm = math.clamp(
			state.goalRpm + tune.IgnitionAccel * deltaTime,
			0,
			math.max(tune.IgnitionRPM, wheelRpm)
		)
		state.isOn = state.goalRpm > tune.IgnitionMinRPM
	end

	local aRpm = math.max(
		(state.goalRpm * (1 - deltaTime) + wheelRpm * deltaTime) * (1 - state.clutchValue)
			+ state.goalRpm * state.clutchValue,
		0
	)
	local clutchP = if state.clutchPressing
		then 0
		else math.min(math.abs(aRpm - state.rpm) / (tune.Flywheel * deltaTime), 0.9)
	state.rpm = aRpm * (1 - clutchP) + state.rpm * clutchP

	if not tune.OverRev and state.rpm > tune.Redline then
		state.rpm = tune.Redline
	end
	if
		state.rpm <= tune.IdleRPM / 4
		and state.stallOk
		and (os.clock() - state.ignitionStartClock >= 0.2)
		and tune.Stall
	then
		state.isOn = false
	end

	ClutchController.update(state, tune, speedKmh, wheelRpm, idleCeiling, inNeutralOrPark)
end

function EngineController.computeTorque(state: DriveState, tune: VehicleTune, deltaTime: number)
	local x = math.max(state.rpm / 1000, 0.001)
	local nTorque = 0
	local eTorque = 0
	local tTorque = 0
	local sTorque = 0

	if tune.Engine then
		local nIdle = torqueCurveBlend(
			tune.IdleRPM / 1000,
			tune.IdleTorque,
			tune.PeakTorqueRPM / 1000,
			tune.PeakTorque,
			tune.PeakTorque,
			tune.IdleTorqueCurve,
			x
		)
		local nRedline = torqueCurveBlend(
			tune.PeakTorqueRPM / 1000,
			tune.PeakTorque,
			tune.Redline / 1000,
			tune.RedlineTorque,
			tune.PeakTorque,
			1 / tune.RedlineTorqueCurve,
			x
		)
		local vvl = if tune.VVLTorque > 0
			then tune.VVLTorque - torqueCurveBlend(
				tune.VVLRPM / 1000,
				0,
				(tune.VVLRPM + tune.VVLTime) / 1000,
				tune.VVLTorque,
				tune.VVLTorque,
				tune.VVLCurve,
				x
			)
			else 0
		local altMeters = Units.studsToMeters(state.centerCFrame.Position.Y)
		local airPressure = math.exp(
			(-9.80665 * 0.0289644 * altMeters) / (8.3142 * (state.globalTemperatureC + 273.15))
		)
		nTorque = (tune.PeakTorque - nIdle - nRedline + vvl) * airPressure

		if tune.Turbochargers > 0 then
			local nHp = (nTorque * x) / 5.252
			local tScale = (state.throttleOut ^ 3) * (100 / tune.T_Size) * nHp
			local tBoostGoal = tune.Turbochargers
				* (
					tScale
					- torqueCurveBlend(
						tune.IdleRPM / 1000,
						tune.T_IdleBoost,
						tune.T_PeakRPM / 1000,
						tune.T_Boost,
						tScale,
						1 / tune.T_Curve,
						x
					)
				)
			if tBoostGoal > state.turboBoost then
				state.turboBoost += math.min(
					tune.T_SpoolIncrease * (tBoostGoal - state.turboBoost),
					tune.T_SpoolIncrease * (10 / tune.T_Size) * tune.Turbochargers
				) * deltaTime
			elseif state.turboBoost > tBoostGoal then
				state.turboBoost += tune.T_SpoolDecrease * (tBoostGoal - state.turboBoost) * deltaTime
			end
			state.turboBoost = math.clamp(state.turboBoost, 0, tune.Turbochargers * tune.T_Boost)
			tTorque = state.turboBoost * tune.T_Efficiency
		end

		if tune.Superchargers > 0 then
			local sIdle = torqueCurveBlend(
				tune.IdleRPM / 1000,
				tune.S_IdleBoost,
				tune.S_PeakRPM / 1000,
				tune.S_Boost,
				tune.S_Boost,
				tune.S_IdleCurve,
				x
			)
			local sRedline = torqueCurveBlend(
				tune.S_PeakRPM / 1000,
				tune.S_Boost,
				tune.Redline / 1000,
				tune.S_RedlineBoost,
				tune.S_Boost,
				1 / tune.S_RedlineCurve,
				x
			)
			local sGoal = tune.Superchargers * state.throttleOut * (tune.S_Boost - sIdle - sRedline)
			if sGoal > state.superBoost then
				state.superBoost =
					math.min(state.superBoost + tune.S_Boost * tune.S_Response * deltaTime, sGoal)
			elseif state.superBoost > sGoal then
				state.superBoost =
					math.max(state.superBoost - tune.S_Boost * tune.S_Response * deltaTime, sGoal)
			end
			sTorque = state.superBoost * tune.S_Efficiency
		end
	end

	if tune.Electric then
		eTorque = tune.E_Torque
			- torqueCurveBlend(
				tune.E_TransitionRPM / 1000,
				tune.E_Torque,
				tune.E_Redline / 1000,
				tune.E_RedlineTorque,
				tune.E_Torque,
				tune.E_Curve,
				x
			)
	end

	local maxLimit = if tune.HPLimit > 0 then tune.HPLimit * (5.252 / x) else math.huge
	local minLimit = if tune.Stall then 0 else tune.IdleTorque
	local total = math.clamp(nTorque + eTorque + tTorque + sTorque, minLimit, maxLimit)
	state.torqueTotal = total
	state.hpTotal = (total * x) / 5.252
end

return table.freeze(EngineController)
