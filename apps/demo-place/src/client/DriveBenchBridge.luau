--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Units = Physics.Units

local ContactAudit = require(script.Parent.ContactAudit)
local ContactTrace = require(script.Parent.ContactTrace)
local FrameProbe = require(script.Parent.FrameProbe)

local DriveBenchBridge = {}

type ClientWheelTrack = {
	part: BasePart,
	motor: Motor6D,
	radiusStuds: number,
	prevY: number?,
	prevDeltaY: number,
}

-- `samples` counts render frames; `heartbeats` counts physics frames, so a run whose client never
-- renders (samples = 0, heartbeats > 0) is told apart from one whose client never ran.
type WheelAuditResult = {
	maxWheelJitterMm: number,
	maxGroundPenetrationM: number,
	samples: number,
	heartbeats: number,
}

local function startClientWheelAudit(): () -> WheelAuditResult
	local vehicles = Workspace:FindFirstChild("Vehicles")
	local car = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	local tracks: { ClientWheelTrack } = {}
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local filterList: { Instance } = {}
	if car ~= nil then
		table.insert(filterList, car)
		local wheelsFolder = car:FindFirstChild("Wheels")
		if wheelsFolder ~= nil then
			for _, w in wheelsFolder:GetChildren() do
				if w:IsA("BasePart") then
					local motor = w:FindFirstChild("WheelVisualMotor")
					if motor ~= nil and motor:IsA("Motor6D") then
						local rAttr = w:GetAttribute("OpenChassisWheelRadiusM")
						local rStuds = if typeof(rAttr) == "number" and rAttr > 0
							then Units.metersToStuds(rAttr)
							else w.Size.Y * 0.5
						table.insert(tracks, {
							part = w,
							motor = motor,
							radiusStuds = rStuds,
							prevY = nil,
							prevDeltaY = 0,
						})
					end
				end
			end
		end
	end
	local track = Workspace:FindFirstChild("TestTrack")
	local pads = if track ~= nil then track:FindFirstChild("SpawnPads") else nil
	if pads ~= nil then
		table.insert(filterList, pads)
	end
	rayParams.FilterDescendantsInstances = filterList
	rayParams.IgnoreWater = true
	rayParams.RespectCanCollide = true

	local samples = 0
	local maxJitterMm = 0
	local maxPenM = 0
	local bindName = "OpenChassisClientWheelAudit"
	local heartbeats = 0
	local heartbeatConn = RunService.Heartbeat:Connect(function()
		heartbeats += 1
	end)

	RunService:BindToRenderStep(bindName, Enum.RenderPriority.Last.Value, function()
		samples += 1
		for _, item in tracks do
			local curY = item.motor.C0.Position.Y
			if item.prevY ~= nil then
				local deltaY = curY - item.prevY
				if item.prevDeltaY * deltaY < 0 then
					local revStuds = math.min(math.abs(item.prevDeltaY), math.abs(deltaY))
					local jitterMm = Units.studsToMeters(revStuds) * 1000
					if jitterMm > maxJitterMm then
						maxJitterMm = jitterMm
					end
				end
				item.prevDeltaY = deltaY
			end
			item.prevY = curY

			local part0 = item.motor.Part0
			local wPos = if part0 ~= nil
				then (part0.CFrame * item.motor.C0 * item.motor.C1:Inverse()).Position
				else item.part.Position
			local res =
				Workspace:Raycast(wPos + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), rayParams)
			if res ~= nil then
				local wheelBottomY = wPos.Y - item.radiusStuds
				local penStuds = math.max(0, res.Position.Y - wheelBottomY)
				local penM = Units.studsToMeters(penStuds)
				if penM > maxPenM then
					maxPenM = penM
				end
			end
		end
	end)

	return function(): WheelAuditResult
		pcall(function()
			RunService:UnbindFromRenderStep(bindName)
		end)
		heartbeatConn:Disconnect()
		return {
			maxWheelJitterMm = maxJitterMm,
			maxGroundPenetrationM = maxPenM,
			samples = samples,
			heartbeats = heartbeats,
		}
	end
end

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

	local activeStopAudit: (() -> WheelAuditResult)? = nil
	local auditFn = folder:WaitForChild("WheelAudit", 5)
	local stopContact: (() -> ContactAudit.ContactReport)? = nil
	local stopFrames: (() -> FrameProbe.FrameStats)? = nil
	local stopTrace: (() -> ContactTrace.TraceReport)? = nil
	if auditFn ~= nil and auditFn:IsA("RemoteFunction") then
		auditFn.OnClientInvoke = function(action: any, arg: any)
			if action == "frameStart" and typeof(arg) == "number" then
				if stopFrames ~= nil then
					stopFrames()
				end
				stopFrames = FrameProbe.start(math.clamp(arg, 0, 0.1))
				return true
			elseif action == "frameStop" then
				local res = if stopFrames ~= nil then stopFrames() else nil
				stopFrames = nil
				return res
			elseif action == "release" and typeof(arg) == "table" then
				-- Release at R (spec §5.4 "Run protocol"): zero throttle, frame floor, probe, trace
				-- and contact audit start together in this one handler.
				local floorSec, obstacle, gateZM = arg.floorSec, arg.obstacle, arg.gateZM
				if
					typeof(floorSec) ~= "number"
					or typeof(obstacle) ~= "string"
					or typeof(gateZM) ~= "number"
				then
					return false
				end
				OpenChassisCore.Client.setVirtualInput({
					throttle = 0,
					brake = 0,
					steer = 0,
					pBrake = false,
				})
				if stopFrames ~= nil then
					stopFrames()
				end
				if stopTrace ~= nil then
					stopTrace()
				end
				if stopContact ~= nil then
					stopContact()
				end
				stopFrames = FrameProbe.start(math.clamp(floorSec, 0, 0.1))
				stopTrace = ContactTrace.start(obstacle, gateZM)
				stopContact = ContactAudit.start(obstacle)
				return true
			elseif action == "traceStop" then
				local res = if stopTrace ~= nil then stopTrace() else nil
				stopTrace = nil
				return res
			elseif action == "contactStart" and typeof(arg) == "string" then
				if stopContact ~= nil then
					stopContact()
				end
				stopContact = ContactAudit.start(arg)
				return true
			elseif action == "contactStop" then
				local res = if stopContact ~= nil then stopContact() else nil
				stopContact = nil
				return res
			elseif action == "start" then
				if activeStopAudit ~= nil then
					activeStopAudit()
				end
				activeStopAudit = startClientWheelAudit()
				return true
			elseif action == "stop" then
				if activeStopAudit ~= nil then
					local res = activeStopAudit()
					activeStopAudit = nil
					return res
				end
				return {
					maxWheelJitterMm = 0,
					maxGroundPenetrationM = 0,
					samples = 0,
					heartbeats = 0,
				}
			end
			return nil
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
