--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StarterPlugin = require("./StarterPlugin")

local WAIT_SECONDS = 30
local TAG = "[OpenChassis StarterPlugin]"

local openChassis = ReplicatedStorage:WaitForChild("OpenChassis", WAIT_SECONDS)
local coreModule = if openChassis ~= nil
	then openChassis:WaitForChild("Core", WAIT_SECONDS)
	else nil
if coreModule == nil or not coreModule:IsA("ModuleScript") then
	warn(`{TAG} ReplicatedStorage.OpenChassis.Core not found; not installed`)
	return
end

-- Core is located at runtime (the OpenChassis install path can vary), so require is dynamic.
local requireOk, core: any = pcall(require :: any, coreModule)
if not requireOk then
	warn(`{TAG} could not load OpenChassis Core; not installed: {core}`)
	return
end

-- `StarterPlugin.install` validates the SDK surface and `minCoreVersion`.
local sdk: any = if typeof(core) == "table" then core.SDK else nil
local ok, err = StarterPlugin.install(sdk)
if not ok then
	warn(`{TAG} not installed: {err}`)
end
