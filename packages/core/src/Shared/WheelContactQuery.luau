--!strict
-- Wheel contact queries (docs/specs/wheel-contact-edge-force.md §3.2-3.4): a strut-axis Spherecast
-- plus a centre Raycast give the candidates; a short world-down probe at the first contact gives
-- the supporting face, whose normal carries the suspension force.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)
local WheelContact = require(ReplicatedStorage.OpenChassis.Physics.WheelContact)

type ContactCandidate = WheelContact.ContactCandidate

export type Contact = {
	candidates: { ContactCandidate },
	results: { RaycastResult? },
	count: number,
	-- AIRBORNE, SUPPORTED or BLOCKED, as returned by `ContactSolve.solveCandidatesInto`.
	state: number,
	first: number,
	supportDirection: Vector3,
}

local PROBE_LENGTH_STUDS = Units.metersToStuds(WheelContact.PROBE_LENGTH_M)

local WheelContactQuery = {}

function WheelContactQuery.newParams(model: Instance): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

function WheelContactQuery.newContact(): Contact
	return {
		candidates = {
			{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
			{ hitDistanceMeters = 0, normalDotUp = 1, state = 0, weight = 0 },
		},
		results = {},
		count = 0,
		state = WheelContact.AIRBORNE,
		first = 0,
		supportDirection = Vector3.yAxis,
	}
end

-- Casts the sphere and the centre ray from `origin` along -`up` and fills the candidates with
-- their travel (m, from the mount) and normal·up. Returns the candidate count.
function WheelContactQuery.query(
	contact: Contact,
	origin: Vector3,
	radiusStuds: number,
	up: Vector3,
	restLengthMeters: number,
	marginMeters: number,
	params: RaycastParams
): number
	local count = 0
	local castLenStuds = Units.metersToStuds(marginMeters + restLengthMeters)
	local sphere = Workspace:Spherecast(origin, radiusStuds, -up * castLenStuds, params)
	if sphere ~= nil then
		count += 1
		local cand = contact.candidates[count]
		cand.hitDistanceMeters = Units.studsToMeters(sphere.Distance) - marginMeters
		cand.normalDotUp = WheelContact.supportCosine(sphere.Normal:Dot(up), sphere.Normal.Y)
		contact.results[count] = sphere
	end
	local ray = Workspace:Raycast(origin, -up * (castLenStuds + radiusStuds), params)
	if ray ~= nil then
		count += 1
		local cand = contact.candidates[count]
		cand.hitDistanceMeters = Units.studsToMeters(ray.Distance - radiusStuds) - marginMeters
		cand.normalDotUp = WheelContact.supportCosine(ray.Normal:Dot(up), ray.Normal.Y)
		contact.results[count] = ray
	end
	for j = count + 1, 2 do
		contact.results[j] = nil
	end
	contact.count = count
	return count
end

-- Travel (m) of the first supported candidate, or `restLen` when none can carry load. Used where
-- no solve runs (initial sync, visual wheels).
function WheelContactQuery.firstSupportedTravel(contact: Contact, restLen: number): number
	local travel = restLen
	for j = 1, contact.count do
		local cand = contact.candidates[j]
		if
			WheelContact.classify(cand.normalDotUp, cand.hitDistanceMeters, restLen)
			== WheelContact.SUPPORTED
		then
			travel = math.min(travel, cand.hitDistanceMeters)
		end
	end
	return travel
end

-- Direction of the face under the first contact (world up when the probe finds no face that can
-- carry load). `origin` and `up` are those of the query.
function WheelContactQuery.resolveSupportDirection(
	contact: Contact,
	origin: Vector3,
	up: Vector3,
	marginMeters: number,
	params: RaycastParams
): Vector3
	local res = if contact.first > 0 then contact.results[contact.first] else nil
	if res == nil then
		contact.supportDirection = Vector3.yAxis
		return Vector3.yAxis
	end
	local travelStuds =
		Units.metersToStuds(contact.candidates[contact.first].hitDistanceMeters + marginMeters)
	local centre = origin - up * travelStuds
	-- The pure helper works in metres; the world is in studs.
	local p = res.Position * Units.METERS_PER_STUD
	local c = centre * Units.METERS_PER_STUD
	local ox, oy, oz = WheelContact.probeOrigin(p.X, p.Y, p.Z, c.X, c.Z)
	local probeOrigin = Vector3.new(ox, oy, oz) / Units.METERS_PER_STUD
	local probe = Workspace:Raycast(probeOrigin, Vector3.new(0, -PROBE_LENGTH_STUDS, 0), params)
	local n = if probe ~= nil then probe.Normal else Vector3.yAxis
	local dx, dy, dz = WheelContact.supportDirection(probe ~= nil, n.X, n.Y, n.Z)
	local dir = Vector3.new(dx, dy, dz)
	contact.supportDirection = dir
	return dir
end

return table.freeze(WheelContactQuery)
