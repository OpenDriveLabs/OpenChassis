--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

OpenChassisCore.Server.start()
