--!strict

local DriveTypes = require("./DriveTypes")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune

local ClutchController = {}

function ClutchController.update(
	state: DriveState,
	tune: VehicleTune,
	speedKmh: number,
	wheelRpm: number,
	idleCeiling: number,
	inNeutralOrPark: boolean
)
	if state.shifting or inNeutralOrPark then
		state.clutchPressing = true
		state.clutchValue = 1
		state.stallOk = false
	end

	if tune.Clutch then
		if state.autoClutch then
			if tune.ClutchType == "Clutch" or tune.ClutchType == "CVT" then
				if state.clutchPressing then
					state.clutchKick = 1
				end
				state.clutchKick *= tune.ClutchEngage / 100
				local rpmInfluence = if tune.ClutchMode == "New"
					then 0
					else math.max(state.rpm * tune.ClutchRPMMult / tune.Redline, 0)
				local engageFactor = (math.max(speedKmh, 0.001) / tune.SpeedEngage)
					/ math.max(math.abs(state.gear), 1)
				state.clutchModulate = math.min(engageFactor + rpmInfluence - state.clutchKick, 1)
			elseif tune.ClutchType == "TorqueConverter" and tune.TQLock then
				if
					(state.throttleOut <= tune.IdleThrottle / 100 and speedKmh < tune.SpeedEngage)
					or (
						state.throttleOut > tune.IdleThrottle / 100
						and state.rpm < tune.RPMEngage
						and wheelRpm < tune.RPMEngage
					)
				then
					state.clutchModulate =
						math.min(state.clutchModulate * (tune.ClutchEngage / 100), 1)
				else
					state.clutchModulate = math.min(
						state.clutchModulate * (tune.ClutchEngage / 100)
							+ (1 - tune.ClutchEngage / 100),
						1
					)
				end
			else
				state.clutchModulate = math.min((state.rpm / tune.Redline) * 0.7, 1)
			end
			state.clutchValue = if not state.clutchPressing
				then math.min(1 - state.clutchModulate, 1)
				else 1
		else
			state.clutchValue = if state.clutchPressing then 1 else 0
		end
		state.stallOk = state.clutchValue <= 0.01 or state.stallOk
	else
		state.stallOk = false
		state.clutchValue = if not state.clutchPressing and not state.shifting then 0 else 1
	end

	if
		state.autoClutch
		and (
			state.starting
			or (tune.RemoveCreep and state.rpm < idleCeiling and state.input.rawThrottle < 0.1)
			or (state.revLimiting and not tune.OverRev)
		)
	then
		state.clutchValue = 1
	end
end

return table.freeze(ClutchController)
