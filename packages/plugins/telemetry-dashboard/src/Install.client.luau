--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dashboard = require("./Dashboard")

local WAIT_SECONDS = 30

local openChassis = ReplicatedStorage:WaitForChild("OpenChassis", WAIT_SECONDS)
local coreModule = if openChassis ~= nil
	then openChassis:WaitForChild("Core", WAIT_SECONDS)
	else nil
if coreModule == nil or not coreModule:IsA("ModuleScript") then
	warn(
		"[OpenChassis Telemetry Dashboard] ReplicatedStorage.OpenChassis.Core not found; not installed"
	)
	return
end

-- Core is found at runtime (install location of OpenChassis varies), so the require is dynamic.
local core: any = (require :: any)(coreModule)
local sdk = core.SDK

local ok, err = Dashboard.install(sdk)
if not ok then
	warn(`[OpenChassis Telemetry Dashboard] not installed: {err}`)
	return
end
