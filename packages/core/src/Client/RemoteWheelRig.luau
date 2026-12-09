--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Suspension = Physics.Suspension
local Units = Physics.Units

local SnapshotCodec = require("../Shared/SnapshotCodec")
local TuneTypes = require("../Shared/TuneTypes")
local VehicleRig = require("../Shared/VehicleRig")

type ResolvedRig = VehicleRig.ResolvedRig
type VehicleTune = TuneTypes.VehicleTune
type VehicleSnapshot = SnapshotCodec.VehicleSnapshot

export type RemoteWheel = {
	motor: Motor6D,
	designPos: Vector3,
	designRot: CFrame,
	spinSign: number,
	isFront: boolean,
	canSteer: number,
	restLenM: number,
	designTravelM: number,
	spinAngleRad: number,
}

local RemoteWheelRig = {}

function RemoteWheelRig.build(rig: ResolvedRig, tune: VehicleTune): { RemoteWheel }
	local susCfg = tune.ShapecastSuspension
	local out: { RemoteWheel } = {}
	for _, wheel in rig.wheels do
		local motorInst = wheel:FindFirstChild("WheelVisualMotor")
		if motorInst == nil or not motorInst:IsA("Motor6D") then
			continue
		end
		local isFront = VehicleRig.isFrontWheelName(wheel.Name)
		local canSteer = if wheel:GetAttribute("SteerDisabled")
			then 1
			elseif isFront or tune.FWSteer ~= "None" then 2
			else 0
		local restLenM = if isFront
			then susCfg.FrontRestLengthMeters
			else susCfg.RearRestLengthMeters
		local cornerTune: Physics.SuspensionCornerTune = {
			naturalFrequencyHz = if isFront
				then susCfg.FrontFrequencyHz
				else susCfg.RearFrequencyHz,
			dampingRatioBump = if isFront then susCfg.FrontDampingBump else susCfg.RearDampingBump,
			dampingRatioRebound = if isFront
				then susCfg.FrontDampingRebound
				else susCfg.RearDampingRebound,
			restLengthMeters = restLenM,
			bumpStopRatio = susCfg.BumpStopRatio,
			bumpStopStiffnessRatio = susCfg.BumpStopStiffnessRatio,
		}
		local cal = Suspension.calibrateCorner(tune.Weight * 0.25, cornerTune)
		local designC0Attr = wheel:GetAttribute("OpenChassisDesignC0")
		local designC0 = if typeof(designC0Attr) == "CFrame" then designC0Attr else motorInst.C0
		local spinSign = if designC0.RightVector:Dot(Vector3.xAxis) >= 0 then -1 else 1
		table.insert(out, {
			motor = motorInst,
			designPos = designC0.Position,
			designRot = designC0.Rotation,
			spinSign = spinSign,
			isFront = isFront,
			canSteer = canSteer,
			restLenM = restLenM,
			designTravelM = restLenM - cal.staticSagMeters,
			spinAngleRad = 0,
		})
	end
	return out
end

function RemoteWheelRig.update(wheels: { RemoteWheel }, sample: VehicleSnapshot, safeDt: number)
	for i, w in wheels do
		if i > 4 then
			break
		end
		local ratio = if i == 1
			then sample.travel0
			elseif i == 2 then sample.travel1
			elseif i == 3 then sample.travel2
			else sample.travel3
		local travelM = ratio * w.restLenM
		local deltaY = Units.metersToStuds(w.designTravelM - travelM)
		local steer = if w.canSteer == 2 and w.isFront then sample.steerRad else 0
		if math.abs(sample.wheelOmegaRadSec) > 0.02 then
			w.spinAngleRad = (w.spinAngleRad + sample.wheelOmegaRadSec * safeDt) % Units.TWO_PI
		end
		local pos = w.designPos
		local steerCf = if steer ~= 0 then CFrame.Angles(0, -steer, 0) else CFrame.identity
		w.motor.C0 = CFrame.new(pos.X, pos.Y + deltaY, pos.Z)
			* steerCf
			* w.designRot
			* CFrame.Angles(w.spinSign * w.spinAngleRad, 0, 0)
	end
end

return table.freeze(RemoteWheelRig)
