--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

export type AuditReport = {
	samples: number,
	maxMoveMeters: number,
	maxSpeedKmh: number,
	maxHorizSpeedKmh: number,
	maxHeightGainM: number,
	maxVerticalVelMs: number,
	maxWheelJitterMm: number,
	maxGroundPenetrationM: number,
	minUpY: number,
	minZMeters: number,
	finalZMeters: number,
	finalVerticalVelMs: number,
	nanDetected: boolean,
}

type WheelTrack = {
	part: BasePart,
	motor: Motor6D?,
	radiusStuds: number,
	prevY: number?,
	prevDeltaY: number,
}

local PhysicsAuditor = {}

local function isFiniteVec(v: Vector3): boolean
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and math.abs(v.X) < 1e9
		and math.abs(v.Y) < 1e9
		and math.abs(v.Z) < 1e9
end

function PhysicsAuditor.start(car: Model): () -> AuditReport
	local seat = car:FindFirstChild("DriveSeat") :: VehicleSeat
	local body = car:FindFirstChild("Body")
	local weightInst = if body ~= nil then body:FindFirstChild("#Weight") else nil
	local refPart: BasePart = if weightInst ~= nil and weightInst:IsA("BasePart")
		then weightInst
		else seat

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local filterList: { Instance } = { car }
	local track = Workspace:FindFirstChild("TestTrack")
	local pads = if track ~= nil then track:FindFirstChild("SpawnPads") else nil
	if pads ~= nil then
		table.insert(filterList, pads)
	end
	rayParams.FilterDescendantsInstances = filterList
	rayParams.IgnoreWater = true
	rayParams.RespectCanCollide = true

	local tracks: { WheelTrack } = {}
	local wheelsFolder = car:FindFirstChild("Wheels")
	if wheelsFolder ~= nil then
		for _, w in wheelsFolder:GetChildren() do
			if w:IsA("BasePart") then
				local motorInst = w:FindFirstChild("WheelVisualMotor")
				local motor: Motor6D? = if motorInst ~= nil and motorInst:IsA("Motor6D")
					then motorInst
					else nil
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

	local startPos = refPart.Position
	local samples = 0
	local maxMoveMeters = 0
	local maxSpeedKmh = 0
	local maxHorizSpeedKmh = 0
	local maxHeightGainM = 0
	local maxVerticalVelMs = 0
	local maxWheelJitterMm = 0
	local maxGroundPenetrationM = 0
	local minUpY = 1
	local minZMeters = Units.studsToMeters(startPos.Z)
	local finalZMeters = minZMeters
	local finalVerticalVelMs = 0
	local nanDetected = false

	local conn = RunService.Heartbeat:Connect(function()
		samples += 1
		local pos = refPart.Position
		local vel = refPart.AssemblyLinearVelocity
		if not isFiniteVec(pos) or not isFiniteVec(vel) then
			nanDetected = true
			return
		end

		local moveM = Units.studsToMeters((pos - startPos).Magnitude)
		if moveM > maxMoveMeters then
			maxMoveMeters = moveM
		end

		local speedKmh = Units.msToKmh(Units.studsToMeters(vel.Magnitude))
		if speedKmh > maxSpeedKmh then
			maxSpeedKmh = speedKmh
		end

		local horizVel = Vector3.new(vel.X, 0, vel.Z)
		local horizKmh = Units.msToKmh(Units.studsToMeters(horizVel.Magnitude))
		if horizKmh > maxHorizSpeedKmh then
			maxHorizSpeedKmh = horizKmh
		end

		local heightGainM = Units.studsToMeters(pos.Y - startPos.Y)
		if heightGainM > maxHeightGainM then
			maxHeightGainM = heightGainM
		end

		local vertVelMs = Units.studsToMeters(vel.Y)
		if vertVelMs > maxVerticalVelMs then
			maxVerticalVelMs = vertVelMs
		end

		local upY = seat.CFrame.UpVector.Y
		if upY < minUpY then
			minUpY = upY
		end

		local zM = Units.studsToMeters(pos.Z)
		if zM < minZMeters then
			minZMeters = zM
		end
		finalZMeters = zM
		finalVerticalVelMs = math.abs(Units.studsToMeters(vel.Y))

		for _, item in tracks do
			local motor = item.motor
			if motor ~= nil then
				local curY = motor.C0.Position.Y
				if item.prevY ~= nil then
					local deltaY = curY - item.prevY
					if item.prevDeltaY * deltaY < 0 then
						local revStuds = math.min(math.abs(item.prevDeltaY), math.abs(deltaY))
						local jitterMm = Units.studsToMeters(revStuds) * 1000
						if jitterMm > maxWheelJitterMm then
							maxWheelJitterMm = jitterMm
						end
					end
					item.prevDeltaY = deltaY
				end
				item.prevY = curY
			end

			local wPos = item.part.Position
			local res =
				Workspace:Raycast(wPos + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), rayParams)
			if res ~= nil then
				local wheelBottomY = wPos.Y - item.radiusStuds
				local penStuds = math.max(0, res.Position.Y - wheelBottomY)
				local penM = Units.studsToMeters(penStuds)
				if penM > maxGroundPenetrationM then
					maxGroundPenetrationM = penM
				end
			end
		end
	end)

	return function(): AuditReport
		conn:Disconnect()
		return {
			samples = samples,
			maxMoveMeters = maxMoveMeters,
			maxSpeedKmh = maxSpeedKmh,
			maxHorizSpeedKmh = maxHorizSpeedKmh,
			maxHeightGainM = maxHeightGainM,
			maxVerticalVelMs = maxVerticalVelMs,
			maxWheelJitterMm = maxWheelJitterMm,
			maxGroundPenetrationM = maxGroundPenetrationM,
			minUpY = minUpY,
			minZMeters = minZMeters,
			finalZMeters = finalZMeters,
			finalVerticalVelMs = finalVerticalVelMs,
			nanDetected = nanDetected,
		}
	end
end

return table.freeze(PhysicsAuditor)
