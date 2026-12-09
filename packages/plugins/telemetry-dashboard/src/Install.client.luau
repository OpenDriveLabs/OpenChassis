--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dashboard = require("./Dashboard")

local WAIT_SECONDS = 30
local TAG = "[OpenChassis Telemetry Dashboard]"

local openChassis = ReplicatedStorage:WaitForChild("OpenChassis", WAIT_SECONDS)
local coreModule = if openChassis ~= nil
	then openChassis:WaitForChild("Core", WAIT_SECONDS)
	else nil
if coreModule == nil or not coreModule:IsA("ModuleScript") then
	warn(`{TAG} ReplicatedStorage.OpenChassis.Core not found; not installed`)
	return
end

-- Core is found at runtime (install location of OpenChassis varies), so the require is dynamic.
local requireOk, core: any = pcall(require :: any, coreModule)
if not requireOk then
	warn(`{TAG} could not load OpenChassis Core; not installed: {core}`)
	return
end

-- `Dashboard.install` validates the SDK surface, so an older core only gets a warning here.
local sdk: any = if typeof(core) == "table" then core.SDK else nil
local ok, err = Dashboard.install(sdk)
if not ok then
	warn(`{TAG} not installed: {err}`)
end
