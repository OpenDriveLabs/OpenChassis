--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveTypes = require("./DriveTypes")
local EngineController = require("./EngineController")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TuneTypes = require("../Shared/TuneTypes")

type DriveState = DriveTypes.DriveState
type VehicleTune = TuneTypes.VehicleTune
type SuspensionState = SuspensionRuntime.SuspensionState

local ContactTractionController = {}

function ContactTractionController.updateWheelMetrics(state: DriveState, susState: SuspensionState)
	local weightBrick = susState.weightBrick
	local chassisCf = weightBrick.CFrame
	local chassisUp = chassisCf.UpVector
	local chassisLook = chassisCf.LookVector

	local speedSum = 0
	local wheelCount = 0
	local driveSum = 0
	local driveCount = 0
	local maxSpin = 0

	for _, corner in susState.corners do
		wheelCount += 1
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local wheelWorld = mountWorld - chassisUp * Units.metersToStuds(corner.currTravelMeters)
		local vStuds = weightBrick:GetVelocityAtPosition(wheelWorld)
		local vLongStuds = math.abs(vStuds:Dot(chassisLook))
		local angSpeed = vLongStuds / math.max(corner.wheelRadiusStuds, 0.05)

		speedSum += vLongStuds
		if corner.driven then
			driveSum += angSpeed
			driveCount += 1
			if angSpeed > maxSpin then
				maxSpin = angSpeed
			end
		end
	end

	state.driveWheelSpeed = if driveCount > 0 then driveSum / driveCount else 0
	state.avgWheelSpeed = if wheelCount > 0 then speedSum / wheelCount else 0
	state.maxWheelSpin = maxSpin
end

function ContactTractionController.step(
	state: DriveState,
	tune: VehicleTune,
	susState: SuspensionState,
	weightBrick: BasePart,
	dt: number
)
	if dt <= 0 then
		return
	end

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

	local brakeForceN = tune.BrakeForce * Units.GRAVITY_EARTH_MS2
	local pBrakeForceN = tune.PBrakeForce * Units.GRAVITY_EARTH_MS2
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

	local bias = if tune.Config == "AWD"
		then (tune.TorqueVector + 1) / 2
		elseif tune.Config == "FWD" then 0
		else 1

	local chassisCf = weightBrick.CFrame
	local chassisUp = chassisCf.UpVector
	local chassisLook = chassisCf.LookVector
	local cornerCount = math.max(#susState.corners, 1)

	state.tcsActive = false
	state.absActive = false
	state.escActive = false

	for _, corner in susState.corners do
		local mountWorld = chassisCf:PointToWorldSpace(corner.mountLocalPos)
		local wheelWorld = mountWorld - chassisUp * Units.metersToStuds(corner.currTravelMeters)
		local vWheelMs = weightBrick:GetVelocityAtPosition(wheelWorld) * Units.METERS_PER_STUD
		local vWheelLong = vWheelMs:Dot(chassisLook)
		corner.spinAngleRad = (
			corner.spinAngleRad + (vWheelLong / math.max(corner.wheelRadiusMeters, 0.05)) * dt
		) % Units.TWO_PI

		if not corner.output.grounded or corner.output.normalForceN <= 0 then
			continue
		end

		local normal = corner.contactNormal
		local baseForward = (chassisCf * CFrame.Angles(0, -corner.steerAngleRad, 0)).LookVector
		local wForward = baseForward - normal * baseForward:Dot(normal)
		if wForward.Magnitude < 1e-4 then
			continue
		end
		wForward = wForward.Unit
		local wRight = wForward:Cross(normal)
		if wRight.Magnitude < 1e-4 then
			continue
		end
		wRight = wRight.Unit

		local vMs = weightBrick:GetVelocityAtPosition(corner.contactPos) * Units.METERS_PER_STUD
		local vLong = vMs:Dot(wForward)
		local vLat = vMs:Dot(wRight)

		local fDrive = 0
		if corner.driven then
			local axleCount = if corner.isFront
				then math.max(susState.frontCount, 1)
				else math.max(susState.rearCount, 1)
			local axleTorqueLbFt = if corner.isFront
				then (state.outTorque * (1 - bias)) / axleCount
				else (state.outTorque * bias) / axleCount
			local axleTorqueNm = axleTorqueLbFt
				* Units.LBFT_TO_NM
				* state.throttleOut
				* engineOn
				* clutchEngageOut
			local gearSign = math.sign(state.gear)
			local maxSpeedMs = if state.speedLimitRadSec > 0
				then state.speedLimitRadSec * corner.wheelRadiusMeters
				else math.huge
			if
				gearSign ~= 0
				and not (math.abs(vLong) >= maxSpeedMs and math.sign(vLong) == gearSign)
			then
				fDrive = (axleTorqueNm / math.max(corner.wheelRadiusMeters, 0.05)) * gearSign
			end
		end

		local axleCount = if corner.isFront
			then math.max(susState.frontCount, 1)
			else math.max(susState.rearCount, 1)
		local axleBrake = (
			brakeForceN * (if corner.isFront then tune.BrakeBias else 1 - tune.BrakeBias)
		) / axleCount
		local axlePBrake = (
			pBrakeForceN * (if corner.isFront then tune.PBrakeBias else 1 - tune.PBrakeBias)
		) / axleCount
		local engineBrake = tune.EBrakeForce
			* clutchEngageOut
			* ((1 - state.throttleOut) * (state.rpm / math.max(tune.Redline, 1)))
		local maxBrakeN = (axleBrake * state.brakeOut) + (axlePBrake * pBrakeActive) + engineBrake

		local fBrake = 0
		if math.abs(vLong) > 0.05 or state.brakeOut > 0.05 or pBrakeActive == 1 then
			local fBrakeCap = (corner.calibration.cornerMassKg * math.abs(vLong)) / dt
			fBrake = -math.sign(vLong) * math.min(maxBrakeN, fBrakeCap)
		end

		local fDrag = (-vLong * (15 + 0.35 * math.abs(vLong))) / cornerCount
		local fx = fDrive + fBrake + fDrag

		local cornerStiff = corner.calibration.cornerMassKg * 14.0
		local fLatCap = (corner.calibration.cornerMassKg * math.abs(vLat)) / dt
		local fy = -math.sign(vLat) * math.min(cornerStiff * math.abs(vLat), fLatCap)

		local maxGrip = susState.visualGripMu * corner.output.normalForceN
		local mag = math.sqrt(fx * fx + fy * fy)
		if mag > maxGrip and mag > 1e-6 then
			local scale = maxGrip / mag
			fx *= scale
			fy *= scale
		end

		local horizImpulse = (wForward * fx + wRight * fy) * (dt * Units.FORCE_N_TO_ROBLOX)
		weightBrick:ApplyImpulseAtPosition(horizImpulse, wheelWorld)
	end
end

return table.freeze(ContactTractionController)
