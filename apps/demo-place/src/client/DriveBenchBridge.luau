--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)

local DriveBenchBridge = {}

local function attachFolder(folder: Instance)
	local inputEvent = folder:WaitForChild("SetInput", 5)
	if inputEvent ~= nil and inputEvent:IsA("RemoteEvent") then
		inputEvent.OnClientEvent:Connect(function(payload: any)
			if payload == nil then
				OpenChassisCore.Client.setVirtualInput(nil)
			elseif typeof(payload) == "table" then
				OpenChassisCore.Client.setVirtualInput(payload)
			end
		end)
	end

	local getTelemetryFn = folder:WaitForChild("GetTelemetry", 5)
	if getTelemetryFn ~= nil and getTelemetryFn:IsA("RemoteFunction") then
		getTelemetryFn.OnClientInvoke = function()
			local reg = OpenChassisCore.Client.getRegistry()
			return {
				clientRunning = OpenChassisCore.Client.isRunning(),
				registryCount = if reg ~= nil then reg.count() else -1,
				sessionActive = OpenChassisCore.Client.isSessionActive(),
				telemetry = OpenChassisCore.Client.getActiveTelemetry(),
			}
		end
	end

	local resetFn = folder:WaitForChild("ResetVehicle", 5)
	if resetFn ~= nil and resetFn:IsA("RemoteFunction") then
		resetFn.OnClientInvoke = function(targetCf: any)
			local cf: CFrame? = if typeof(targetCf) == "CFrame" then targetCf else nil
			OpenChassisCore.Client.resetActiveVehicle(cf)
			return true
		end
	end
end

function DriveBenchBridge.start()
	local existing = ReplicatedStorage:FindFirstChild("OpenChassisDriveBench")
	if existing ~= nil then
		task.spawn(attachFolder, existing)
		return
	end

	local conn: RBXScriptConnection? = nil
	conn = ReplicatedStorage.ChildAdded:Connect(function(child: Instance)
		if child.Name == "OpenChassisDriveBench" then
			if conn ~= nil then
				conn:Disconnect()
				conn = nil
			end
			task.spawn(attachFolder, child)
		end
	end)
end

return table.freeze(DriveBenchBridge)
