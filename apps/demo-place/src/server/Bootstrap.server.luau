--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

local DriveBench = require(script.Parent.DriveBench)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

TestTrackBuilder.ensureBuilt()
OpenChassisCore.Server.start()
DriveBench.tryRun()
