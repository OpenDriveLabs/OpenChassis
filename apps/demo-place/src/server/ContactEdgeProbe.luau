--!strict
-- DriveBench static check `ContactEdgeProbe` (docs/specs/wheel-contact-edge-force.md §5.2): runs
-- the real Roblox queries (`WheelContactQuery` + `ContactSolve`) on deterministic fixtures and
-- reports each next to the baseline query and force rule (sphere, else centre ray, if n.u > 0.25;
-- load scaled by c; force along the hit normal when its world Y >= 0.85, else world up).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ContactSolve = require(ReplicatedStorage.OpenChassis.Physics.ContactSolve)
local Suspension = require(ReplicatedStorage.OpenChassis.Physics.Suspension)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)
local WheelContact = require(ReplicatedStorage.OpenChassis.Physics.WheelContact)
local WheelContactQuery = require(ReplicatedStorage.OpenChassis.Core.Shared.WheelContactQuery)

local DriveManeuvers = require(script.Parent.DriveManeuvers)

type Probe = { state: number, fz: number, longFrac: number, baseFz: number, baseLongFrac: number }

local RADIUS_M, MARGIN_M = 0.34, 0.55
local TUNE: Suspension.SuspensionCornerTune = {
	naturalFrequencyHz = 1.55,
	dampingRatioBump = 0.52,
	dampingRatioRebound = 0.80,
	restLengthMeters = 0.42,
	bumpStopRatio = 0.82,
	bumpStopStiffnessRatio = 2.5,
}
-- Baseline solver cut-off (v0.5.2 MIN_SURFACE_NORMAL_DOT_UP).
local BASE_MIN_DOT = 0.35
local X0, Y0, Z0 = 400, 50, 400 -- fixture origin (m); the probe floor's top is at Y0

local ContactEdgeProbe = {}

local function block(parent: Instance, name: string, size: Vector3, centre: Vector3)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.Size = size * Units.STUDS_PER_METER
	part.CFrame = CFrame.new(centre * Units.STUDS_PER_METER)
	part.Parent = parent
end

local function probe(
	cal: Suspension.CornerCalibration,
	params: RaycastParams,
	originM: Vector3,
	up: Vector3
): Probe
	local origin = originM * Units.STUDS_PER_METER
	local radiusStuds = Units.metersToStuds(RADIUS_M)
	local contact = WheelContactQuery.newContact()
	local count = WheelContactQuery.query(
		contact,
		origin,
		radiusStuds,
		up,
		TUNE.restLengthMeters,
		MARGIN_M,
		params
	)
	local out = Suspension.solveCorner(cal, TUNE, {
		grounded = false,
		hitDistanceMeters = 0,
		compressionVelocityMs = 0,
		surfaceNormalDotUp = 1,
	}, 1 / 60)
	local state, first =
		ContactSolve.solveCandidatesInto(cal, TUNE, contact.candidates, count, 0, 1 / 60, out)
	contact.state, contact.first = state, first
	local dir = if first > 0
		then WheelContactQuery.resolveSupportDirection(contact, origin, up, MARGIN_M, params)
		else Vector3.yAxis
	local res: Probe = {
		state = state,
		fz = out.normalForceN,
		longFrac = math.abs(dir.Z),
		baseFz = 0,
		baseLongFrac = 0,
	}

	-- Baseline: castWheel + c-scaled load + world-Y gated hit-normal direction.
	local castLen = Units.metersToStuds(MARGIN_M + TUNE.restLengthMeters)
	local hit = Workspace:Spherecast(origin, radiusStuds, -up * castLen, params)
	local hDist = if hit ~= nil then hit.Distance else 0
	if hit == nil or hit.Normal:Dot(up) <= 0.25 then
		hit = Workspace:Raycast(origin, -up * (castLen + radiusStuds), params)
		hDist = if hit ~= nil then math.max(0, hit.Distance - radiusStuds) else 0
	end
	if hit ~= nil and hit.Normal:Dot(up) > 0.25 then
		local c = hit.Normal:Dot(up)
		local unscaled = Suspension.solveCorner(cal, TUNE, {
			grounded = true,
			hitDistanceMeters = Units.studsToMeters(hDist) - MARGIN_M,
			compressionVelocityMs = 0,
			surfaceNormalDotUp = 1,
		}, 1 / 60).normalForceN
		res.baseFz = if c >= BASE_MIN_DOT then unscaled * c else 0
		res.baseLongFrac = if hit.Normal.Y >= 0.85 then math.abs(hit.Normal.Z) else 0
	end
	return res
end

local function describe(name: string, p: Probe, ok: boolean): string
	local stateName = if p.state == WheelContact.SUPPORTED
		then "Supported"
		elseif p.state == WheelContact.BLOCKED then "Blocked"
		else "Airborne"
	return string.format(
		"%s:%s %s Fz=%.0fN long=%.3f | base Fz=%.0fN long=%.3f",
		name,
		if ok then "ok" else "FAIL",
		stateName,
		p.fz,
		p.longFrac,
		p.baseFz,
		p.baseLongFrac
	)
end

function ContactEdgeProbe.ContactEdgeProbe(): DriveManeuvers.ManeuverResult
	local folder = Instance.new("Folder")
	folder.Name = "ContactEdgeProbeFixtures"
	folder.Parent = Workspace
	block(folder, "ProbeFloor", Vector3.new(60, 0.4, 20), Vector3.new(X0 + 20, Y0 - 0.2, Z0))
	-- A: 0.20 m step, 3.0 m long, 4.0 m wide; near face at Z0.
	block(folder, "StepA", Vector3.new(4, 0.2, 3), Vector3.new(X0, Y0 + 0.1, Z0 - 1.5))
	-- B: 1.18 m block, near face at Z0.
	block(folder, "BlockB", Vector3.new(4, 1.18, 3), Vector3.new(X0 + 10, Y0 + 0.59, Z0 - 1.5))
	-- E: 1.18 m x 0.5 m block, inner face 0.20 m to the side of the wheel plane.
	block(folder, "BlockE", Vector3.new(0.5, 1.18, 3), Vector3.new(X0 + 20.45, Y0 + 0.59, Z0))
	-- T: 1.18 m wall, near face at Z0, met by a chassis tilted 30 deg toward it.
	block(folder, "WallT", Vector3.new(6, 1.18, 1), Vector3.new(X0 + 30, Y0 + 0.59, Z0 - 0.5))

	local cal = Suspension.calibrateCorner(360, TUNE)
	local params = WheelContactQuery.newParams(Instance.new("Folder"))
	local level = Vector3.yAxis
	local tilted = Vector3.new(0, math.cos(math.rad(30)), math.sin(math.rad(30)))
	local yRide = 1.207

	local lines, passed = {}, true
	local function check(name: string, p: Probe, ok: boolean)
		passed = passed and ok
		table.insert(lines, describe(name, p, ok))
	end

	local flat = probe(cal, params, Vector3.new(X0 + 40, Y0 + yRide, Z0), level)
	check("Flat", flat, flat.state == WheelContact.SUPPORTED and flat.fz > 0)
	for _, z in { Z0 + 0.16, Z0 - 3 - 0.16 } do
		local a = probe(cal, params, Vector3.new(X0, Y0 + yRide + 0.2, z), level)
		check(
			if z > Z0 then "A-lead" else "A-trail",
			a,
			a.state == WheelContact.SUPPORTED and a.fz > 0 and a.longFrac <= 0.01
		)
	end
	local b = probe(cal, params, Vector3.new(X0 + 10, Y0 + 1.37, Z0 + 0.16), level)
	check("B", b, b.state ~= WheelContact.SUPPORTED and b.fz == 0)
	local e = probe(cal, params, Vector3.new(X0 + 20, Y0 + yRide, Z0), level)
	check("E", e, e.state == WheelContact.SUPPORTED and math.abs(e.fz - flat.fz) <= 0.01 * flat.fz)
	local t = probe(cal, params, Vector3.new(X0 + 30, Y0 + 1.2, Z0 + 0.69), tilted)
	check("T-tilted-wall", t, t.state ~= WheelContact.SUPPORTED and t.fz == 0)

	folder:Destroy()
	return { name = "ContactEdgeProbe", passed = passed, details = table.concat(lines, "; ") }
end

return table.freeze(ContactEdgeProbe)
