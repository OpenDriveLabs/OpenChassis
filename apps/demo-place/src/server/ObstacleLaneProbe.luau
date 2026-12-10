--!strict
-- Car placement and lane measurements for the obstacle lanes (ObstacleTrackBuilder): the lane
-- runs toward -Z and every obstacle face sits at `ObstacleTrackBuilder.FACE_Z_M`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)
local TestTrackBuilder = require(script.Parent.TestTrackBuilder)

type DriverBridge = DriveManeuvers.DriverBridge

local FACE_Z_M = ObstacleTrackBuilder.FACE_Z_M

local ObstacleLaneProbe = {}

function ObstacleLaneProbe.refPart(car: Model): BasePart
	local body = car:FindFirstChild("Body")
	local weight = if body ~= nil then body:FindFirstChild("#Weight") else nil
	if weight ~= nil and weight:IsA("BasePart") then
		return weight
	end
	return car:FindFirstChild("DriveSeat") :: BasePart
end

-- Signed speed along the lane (km/h, + toward the obstacle at -Z) and horizontal speed (km/h).
function ObstacleLaneProbe.laneKmh(part: BasePart): (number, number)
	local v = part.AssemblyLinearVelocity
	local h = Units.msToKmh(Units.studsToMeters(Vector3.new(v.X, 0, v.Z).Magnitude))
	return Units.msToKmh(Units.studsToMeters(-v.Z)), h
end

-- Front wheel centre z (m): the most forward (-Z) front wheel.
function ObstacleLaneProbe.frontWheelZ(car: Model): number
	local wheels = car:FindFirstChild("Wheels")
	local z = math.huge
	if wheels ~= nil then
		for _, w in wheels:GetChildren() do
			if w:IsA("BasePart") and (w.Name == "FL" or w.Name == "FR" or w.Name == "F") then
				z = math.min(z, Units.studsToMeters(w.Position.Z))
			end
		end
	end
	return z
end

-- Gap (m) between the front of the `#CollisionHull` box and the obstacle face.
function ObstacleLaneProbe.hullGapM(car: Model): number
	local body = car:FindFirstChild("Body")
	local hull = if body ~= nil then body:FindFirstChild("#CollisionHull") else nil
	if hull == nil or not hull:IsA("BasePart") then
		return math.huge
	end
	local cf, s = hull.CFrame, hull.Size
	local extentZ = 0.5
		* (
			math.abs(cf.XVector.Z) * s.X
			+ math.abs(cf.YVector.Z) * s.Y
			+ math.abs(cf.ZVector.Z) * s.Z
		)
	return Units.studsToMeters(cf.Position.Z - extentZ) - FACE_Z_M
end

-- Places the car on a lane pad with its front wheel centres `aheadOfFaceM` before the obstacle
-- face, and lets it settle for 1 s with the parking brake on.
function ObstacleLaneProbe.placeBeforeFace(
	car: Model,
	bridge: DriverBridge,
	padName: string,
	aheadOfFaceM: number
)
	bridge.setInput(0, 0, 0, true)
	local cf = TestTrackBuilder.computePadCFrame(car, padName, 0)
	if cf == nil then
		return
	end
	car:PivotTo(cf)
	local shiftStuds =
		Units.metersToStuds(FACE_Z_M + aheadOfFaceM - ObstacleLaneProbe.frontWheelZ(car))
	local target = cf + Vector3.new(0, 0, shiftStuds)
	TestTrackBuilder.placeVehicleOnPad(car, padName, 0)
	car:PivotTo(target)
	bridge.resetVehicle(target)
	task.wait(1.0)
end

return table.freeze(ObstacleLaneProbe)
