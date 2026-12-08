--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveTypes = require("./DriveTypes")
local EngineController = require("./EngineController")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type WheelRuntime = DriveTypes.WheelRuntime
type VehicleTune = TuneTypes.VehicleTune

local PowertrainController = {}

function PowertrainController.updateWheelMetrics(state: DriveState, wheels: { WheelRuntime })
	local rotSum = 0
	local wheelCount = 0
	local driveSum = 0
	local driveCount = 0
	local maxSpin = 0

	for _, data in wheels do
		wheelCount += 1
		data.rotVelocityMag = data.part.AssemblyAngularVelocity.Magnitude
		data.wheelVelocityMag = data.part.AssemblyLinearVelocity.Magnitude

		table.insert(data.speedSamples, data.rotVelocityMag)
		if #data.speedSamples > 8 then
			table.remove(data.speedSamples, 1)
		end

		local sum = 0
		for _, sample in data.speedSamples do
			sum += sample
		end
		local avg = sum / #data.speedSamples
		data.avgRotSpeed = avg

		if data.driven then
			driveSum += avg
			driveCount += 1
			if avg > maxSpin then
				maxSpin = avg
			end
		end

		rotSum += avg * (data.size.Y / 2)
	end

	state.driveWheelSpeed = if driveCount > 0 then driveSum / driveCount else 0
	state.avgWheelSpeed = if wheelCount > 0 then rotSum / wheelCount else 0
	state.maxWheelSpin = maxSpin
end

function PowertrainController.step(
	state: DriveState,
	tune: VehicleTune,
	wheels: { WheelRuntime },
	weightBrick: BasePart,
	dt: number
)
	local deltaTime = dt * 60
	local fFD = tune.FinalDrive * tune.FDMult
	local fFDr = fFD * 30 / math.pi

	if tune.ClutchType == "CVT" then
		local denom = state.driveWheelSpeed * fFDr
		local targetRpm = tune.IdleRPM + (tune.CVTRPM - tune.IdleRPM) * state.throttleOut
		state.cvtRatio = if math.abs(denom) > 1e-6
			then math.clamp(targetRpm / denom, tune.CVTMinRatio, tune.CVTMaxRatio)
			else tune.CVTMaxRatio
		state.currentRatio = state.cvtRatio
	else
		local ratioIdx = math.clamp(state.gear + 2 + state.parkingGearOffset, 1, #tune.Ratios)
		state.currentRatio = tune.Ratios[ratioIdx] or 0
	end

	state.speedLimitRadSec = if state.currentRatio * fFDr ~= 0
		then tune.Redline / (fFDr * state.currentRatio)
		else 0

	EngineController.updateRpmAndClutch(state, tune, deltaTime, fFDr)
	EngineController.computeTorque(state, tune, deltaTime)

	local cGrav = (if tune.GravComp > 0 then tune.GravComp else Workspace.Gravity)
		* tune.InclineComp
		/ 35
	local iComp = state.centerCFrame.LookVector.Y * cGrav * math.sign(state.gear)
	state.outTorque = state.torqueTotal * state.currentRatio * fFD * math.max(1, 1 + iComp)

	local brakeForce = Units.newtonsToRobloxForce(tune.BrakeForce * Units.GRAVITY_EARTH_MS2)
	local fBrake = brakeForce * tune.BrakeBias
	local rBrake = brakeForce * (1 - tune.BrakeBias)
	local pBrakeForce = Units.newtonsToRobloxForce(tune.PBrakeForce * Units.GRAVITY_EARTH_MS2)
	local fPBrake = pBrakeForce * tune.PBrakeBias
	local rPBrake = pBrakeForce * (1 - tune.PBrakeBias)

	local pBrakeActive = if state.pBrake or state.gear == -2 then 1 else 0
	local engineOn = if state.isOn then 1 else 0
	local idleCeiling = tune.IdleRPM + tune.IdlePadding
	local clutchEngageOut = if state.clutchPressing
			or (
				state.autoClutch
				and (
					state.starting
					or (
						tune.RemoveCreep
						and state.rpm < idleCeiling
						and state.input.rawThrottle < 0.1
					)
				)
			)
		then 0
		else 1

	local speedKmh = Units.msToKmh(Units.studsToMeters(state.velocity.Magnitude))
	local gravStuds = if tune.GravComp > 0 then tune.GravComp else Workspace.Gravity
	local gVec = weightBrick.CFrame:VectorToObjectSpace(
		state.acceleration / (Units.STUDS_PER_METER * Units.studsToMeters(gravStuds))
	)

	state.tcsActive = false
	state.absActive = false
	state.escActive = false

	for _, data in wheels do
		local throt = state.throttleOut
		local brake = state.brakeOut

		local tqEsc = 0
		if
			data.name ~= "F"
			and data.name ~= "R"
			and state.escEnabled
			and speedKmh > tune.ESCSpeed
		then
			if math.sign(state.steerCurrent) ~= math.sign(gVec.X) then
				local diff = state.steerCurrent
					- (
						gVec.X
						* -math.sign(state.centerCFrame:VectorToObjectSpace(state.velocity).Z)
					)
				if math.abs(diff) > tune.ESCThreshold then
					local escBias = tune.ESCVector + 1
					local escVector = if data.isFront then 2 - escBias else escBias
					local sideSign = if data.name == "FL" or data.name == "RL" then 1 else -1
					tqEsc = sideSign * math.sign(diff) * escVector
					throt += (math.max(tqEsc, 0) - throt) * (tune.ESCThrottle / 100)
					brake += (-math.min(tqEsc, 0) - brake) * (tune.ESCBrake / 100)
				end
			end
		end
		if tqEsc ~= 0 then
			state.escActive = true
		end
		data.escRatio = tqEsc

		local wheelSurfaceKmh =
			Units.msToKmh(Units.studsToMeters(data.rotVelocityMag * (data.size.Y / 2)))
		local wheelLinearKmh = Units.msToKmh(Units.studsToMeters(data.wheelVelocityMag))
		local slipKmh = math.abs(wheelSurfaceKmh - wheelLinearKmh)

		local tqAbs = 1
		if state.absEnabled and brake > 0 then
			tqAbs = 1
				- (
					math.min(math.max(0, slipKmh - tune.ABSThreshold) / tune.ABSGradient, 1)
					* (1 - tune.ABSLimit / 100)
				)
		end
		if tqAbs < 1 then
			state.absActive = true
		end
		data.absRatio = 1 - tqAbs

		if data.av == nil or data.bv == nil then
			continue
		end

		if data.driven then
			local diffMult = 1
			if data.oppositeWheel ~= nil then
				local oppSpeed =
					math.max(data.oppositeWheel.part.AssemblyAngularVelocity.Magnitude, 0.001)
				local preload = if data.isFront then tune.FDiffPreload else tune.RDiffPreload
				local pwr = if data.isFront then tune.FDiffPower else tune.RDiffPower
				local coast = if data.isFront then tune.FDiffCoast else tune.RDiffCoast
				local avg = ((data.rotVelocityMag / oppSpeed) - 1) * (preload / 10)
				diffMult = math.ceil(
					math.clamp(
						1
							- (
								((pwr / 100) * avg * state.throttleOut)
								+ ((coast / 100) * avg * (1 - state.throttleOut))
							),
						0,
						2
					) * 100
				) / 100
			end

			local bias = if tune.Config == "AWD"
				then (tune.TorqueVector + 1) / 2
				elseif tune.Config == "FWD" then 0
				else 1
			local axleTorque = if data.isFront
				then (state.outTorque * (1 - bias)) / math.max(state.frontWheelCount, 1)
				else (state.outTorque * bias) / math.max(state.rearWheelCount, 1)

			local tqTcs = 1
			if state.tcsEnabled and throt > tune.IdleThrottle / 100 then
				tqTcs = 1
					- (
						math.min(math.max(0, slipKmh - tune.TCSThreshold) / tune.TCSGradient, 1)
						* (1 - tune.TCSLimit / 100)
					)
			end
			if tqTcs < 1 then
				state.tcsActive = true
			end
			data.tcsRatio = 1 - tqTcs

			local tqOut = (
				axleTorque
				* Units.LBFT_TO_NM
				* Units.TORQUE_NM_TO_ROBLOX
				* throt
				* tqTcs
				* engineOn
				* clutchEngageOut
			) + (state.flywheelEnergy / math.max(state.drivenWheelCount, 1))
			data.av.MotorMaxTorque = tqOut * diffMult
			data.av.AngularVelocity = state.speedLimitRadSec * math.sign(state.gear)

			local axleBrake = if data.isFront then fBrake else rBrake
			local axlePBrake = if data.isFront then fPBrake else rPBrake
			data.bv.MotorMaxTorque = (axleBrake * brake * tqAbs)
				+ (tune.EBrakeForce * clutchEngageOut * ((1 - throt) * (state.rpm / tune.Redline)))
				+ (axlePBrake * pBrakeActive)
		else
			data.av.MotorMaxTorque = 0
			data.av.AngularVelocity = 0
			local axleBrake = if data.isFront then fBrake else rBrake
			local axlePBrake = if data.isFront then fPBrake else rPBrake
			data.bv.MotorMaxTorque = (axleBrake * brake * tqAbs) + (axlePBrake * pBrakeActive)
		end
	end
end

return table.freeze(PowertrainController)
