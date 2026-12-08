--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

local DriveBench = require(script.Parent.DriveBench)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

TestTrackBuilder.ensureBuilt()

local vehicles = Workspace:FindFirstChild("Vehicles")
local demoCar = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
if demoCar ~= nil and demoCar:IsA("Model") then
	TestTrackBuilder.placeVehicleOnPad(demoCar, "DefaultPad", 0)
end

OpenChassisCore.Server.start()
DriveBench.tryRun()
