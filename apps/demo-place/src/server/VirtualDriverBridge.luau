--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FrameRateVerdict = require(script.Parent.FrameRateVerdict)
local MultiFpsVerdict = require(script.Parent.MultiFpsVerdict)

export type WheelAuditMetrics = {
	maxWheelJitterMm: number,
	maxGroundPenetrationM: number,
	samples: number,
	heartbeats: number?,
}

-- Client contact evidence on one named obstacle (client/ContactAudit.luau).
export type ContactMetrics = {
	frames: number,
	supportedSteps: number,
	blockedSteps: number,
	airborneSteps: number,
	peakObstacleLoadN: number,
	minGroundedLoadN: number,
	positiveDriveImpulseNms: number,
	peakDriveTorqueNm: number,
}

-- Client frame timing (client/FrameProbe.luau).
export type FrameStats = FrameRateVerdict.FrameStats

-- Client contact trace (client/ContactTrace.luau, spec §5.4 Amendment 2).
export type Trace = MultiFpsVerdict.Trace

export type DriverBridge = {
	-- One client call at R: zero throttle, frame floor, frame probe, contact trace and audit.
	release: (floorSec: number, obstacleName: string, gateZM: number) -> boolean,
	stopTrace: () -> Trace?,
	startFrameProbe: (frameFloorSec: number) -> boolean,
	stopFrameProbe: () -> FrameStats?,
	startContactAudit: (obstacleName: string) -> (),
	stopContactAudit: () -> ContactMetrics?,
	setInput: (throttle: number, brake: number, steer: number, pBrake: boolean?) -> (),
	clearInput: () -> (),
	resetVehicle: (targetCf: CFrame?) -> (),
	unseat: () -> (),
	sit: () -> boolean,
	startWheelAudit: () -> (),
	stopWheelAudit: () -> WheelAuditMetrics,
	readTelemetry: () -> any,
}

local VirtualDriverBridge = {}

function VirtualDriverBridge.setup(car: Model): (DriverBridge?, () -> (), string?)
	local deadline = os.clock() + 10
	while car:GetAttribute("OpenChassisInitialized") ~= true and os.clock() < deadline do
		task.wait(0.05)
	end
	if car:GetAttribute("OpenChassisInitialized") ~= true then
		return nil, function() end, "Timed out waiting for DemoCar initialization"
	end

	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local character = player.Character or player.CharacterAdded:Wait()
	while not character:IsDescendantOf(Workspace) and os.clock() < deadline + 5 do
		task.wait(0.05)
	end
	local humanoid = character:WaitForChild("Humanoid", 5)
	local seat = car:FindFirstChild("DriveSeat")
	if not (humanoid and humanoid:IsA("Humanoid") and seat and seat:IsA("VehicleSeat")) then
		return nil, function() end, "Missing Humanoid or DriveSeat for VirtualDriver"
	end

	local folder = Instance.new("Folder")
	folder.Name = "OpenChassisDriveBench"
	local inputEvent = Instance.new("RemoteEvent")
	inputEvent.Name = "SetInput"
	inputEvent.Parent = folder
	local telemetryFn = Instance.new("RemoteFunction")
	telemetryFn.Name = "GetTelemetry"
	telemetryFn.Parent = folder
	local resetFn = Instance.new("RemoteFunction")
	resetFn.Name = "ResetVehicle"
	resetFn.Parent = folder
	local wheelAuditFn = Instance.new("RemoteFunction")
	wheelAuditFn.Name = "WheelAudit"
	wheelAuditFn.Parent = folder
	folder.Parent = ReplicatedStorage

	local sessionReady = false
	local lastDiag = "none"
	local readyDeadline = os.clock() + 8
	while os.clock() < readyDeadline do
		if seat.Occupant ~= humanoid then
			seat:Sit(humanoid)
		end
		local ok, res = pcall(function()
			return telemetryFn:InvokeClient(player)
		end)
		if ok and typeof(res) == "table" then
			lastDiag = string.format(
				"clientRun=%s reg=%s sess=%s occ=%s",
				tostring(res.clientRunning),
				tostring(res.registryCount),
				tostring(res.sessionActive),
				tostring(seat.Occupant == humanoid)
			)
			if res.sessionActive == true then
				sessionReady = true
				break
			end
		else
			lastDiag = "invokeErr:" .. tostring(res)
		end
		task.wait(0.1)
	end
	if not sessionReady then
		folder:Destroy()
		return nil, function() end, "Timed out waiting for client DriveSession (" .. lastDiag .. ")"
	end

	local bridge: DriverBridge = {
		setInput = function(throttle: number, brake: number, steer: number, pBrake: boolean?)
			inputEvent:FireClient(
				player,
				{ throttle = throttle, brake = brake, steer = steer, pBrake = pBrake }
			)
		end,
		clearInput = function()
			inputEvent:FireClient(player, nil)
		end,
		resetVehicle = function(targetCf: CFrame?)
			pcall(function()
				resetFn:InvokeClient(player, targetCf)
			end)
		end,
		unseat = function()
			humanoid.Sit = false
			local unseatDeadline = os.clock() + 1.5
			while
				(seat.Occupant ~= nil or seat:FindFirstChild("SeatWeld") ~= nil)
				and os.clock() < unseatDeadline
			do
				task.wait(0.03)
			end
			character:PivotTo(car:GetPivot() * CFrame.new(12.5, 2, 0))
			task.wait(0.1)
		end,
		sit = function(): boolean
			seat:Sit(humanoid)
			local sitDeadline = os.clock() + 4.0
			while os.clock() < sitDeadline do
				local ok, res = pcall(function()
					return telemetryFn:InvokeClient(player)
				end)
				if ok and typeof(res) == "table" and res.sessionActive == true then
					return true
				end
				task.wait(0.02)
			end
			return false
		end,
		startWheelAudit = function()
			pcall(function()
				wheelAuditFn:InvokeClient(player, "start")
			end)
		end,
		stopWheelAudit = function(): WheelAuditMetrics
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(player, "stop")
			end)
			if ok and typeof(res) == "table" then
				return res :: WheelAuditMetrics
			end
			return { maxWheelJitterMm = 0, maxGroundPenetrationM = 0, samples = 0 }
		end,
		release = function(floorSec: number, obstacleName: string, gateZM: number): boolean
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(
					player,
					"release",
					{ floorSec = floorSec, obstacle = obstacleName, gateZM = gateZM }
				)
			end)
			return ok and res == true
		end,
		stopTrace = function(): Trace?
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(player, "traceStop")
			end)
			return if ok and typeof(res) == "table" then res :: Trace else nil
		end,
		startFrameProbe = function(frameFloorSec: number): boolean
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(player, "frameStart", frameFloorSec)
			end)
			return ok and res == true
		end,
		stopFrameProbe = function(): FrameStats?
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(player, "frameStop")
			end)
			return if ok and typeof(res) == "table" then res :: FrameStats else nil
		end,
		startContactAudit = function(obstacleName: string)
			pcall(function()
				wheelAuditFn:InvokeClient(player, "contactStart", obstacleName)
			end)
		end,
		stopContactAudit = function(): ContactMetrics?
			local ok, res = pcall(function()
				return wheelAuditFn:InvokeClient(player, "contactStop")
			end)
			return if ok and typeof(res) == "table" then res :: ContactMetrics else nil
		end,
		readTelemetry = function(): any
			return telemetryFn:InvokeClient(player)
		end,
	}
	return bridge, function()
		bridge.clearInput()
		folder:Destroy()
	end, nil
end

return table.freeze(VirtualDriverBridge)
