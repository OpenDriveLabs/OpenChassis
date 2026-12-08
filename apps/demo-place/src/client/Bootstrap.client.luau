--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

local DriveBenchBridge = require(script.Parent.DriveBenchBridge)

OpenChassisCore.Client.start()
DriveBenchBridge.start()
