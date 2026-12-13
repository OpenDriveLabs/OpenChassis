--!strict
-- DriveBench-only contact trace for `ObstacleStepCoastMultiFps`
-- (docs/specs/wheel-contact-edge-force.md §5.4, "Contact trace"). Read in `PostSimulation`, after
-- physics: each sample pairs the pose `DriveSession` stepped from (`state.centerCFrame`,
-- `state.velocity`) with the suspension output of that same step, identified by
-- `state.stepCount`. Distances use the chassis-fixed suspension mounts the runtime casts from.
-- A stale, skipped or foreign step breaks the trace.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local Units = Physics.Units
local WheelContact = Physics.WheelContact

export type TraceSample = {
	x: number, -- front-mount distance past G along the lane (m)
	v: number, -- COM speed along the lane (km/h, + toward the obstacle)
	dt: number, -- raw deltaTimeSim of this step (s)
	t: number, -- elapsed simulation time at the start of this step (s)
	fl: boolean, -- FL Supported on the obstacle
	fr: boolean,
	flFz: number, -- FL normalForceN (N)
	frFz: number,
}

export type TraceReport = {
	samples: { TraceSample },
	wSusLongJ: number,
	broken: boolean,
	brokenReason: string?,
}

-- The lane runs toward -Z (ObstacleLaneProbe).
local LANE = Vector3.new(0, 0, -1)

local ContactTrace = {}

local function onObstacle(corner: any, obstacleName: string): boolean
	local contact = corner.contact
	for j = 1, contact.count do
		local res = contact.results[j]
		if
			res ~= nil
			and res.Instance.Name == obstacleName
			and contact.candidates[j].state == WheelContact.SUPPORTED
		then
			return true
		end
	end
	return false
end

-- `gateZM`: z (m) of the entry gate G on the mount datum; distances grow toward -Z.
function ContactTrace.start(obstacleName: string, gateZM: number): () -> TraceReport
	local report: TraceReport = { samples = {}, wSusLongJ = 0, broken = false, brokenReason = nil }
	-- Captured in the release handler: a callback for this baseline step began before release.
	local session = OpenChassisCore.Client.getActiveSession()
	local baseline = if session ~= nil then session.getState().stepCount else 0
	local lastStep: number? = nil
	local simTime = 0

	local function breakTrace(reason: string)
		if not report.broken then
			report.broken, report.brokenReason = true, reason
		end
	end
	if session == nil then
		breakTrace("no session")
	end

	local conn = RunService.PostSimulation:Connect(function()
		if report.broken or session == nil then
			return
		end
		if OpenChassisCore.Client.getActiveSession() ~= session then
			breakTrace("session changed")
			return
		end
		local state = session.getState()
		local step = state.stepCount
		if lastStep == nil then
			if step == baseline then
				return -- began before release
			elseif step ~= baseline + 1 then
				breakTrace("first step not baseline + 1")
				return
			end
		elseif step ~= lastStep + 1 then
			breakTrace(if step == lastStep then "stale step" else "missed step")
			return
		end
		lastStep = step
		local sus = session.getSuspension()
		local frontZ = math.huge
		local fLong = 0
		for _, corner in sus.corners do
			if corner.isFront then
				local mount = state.centerCFrame:PointToWorldSpace(corner.mountLocalPos)
				frontZ = math.min(frontZ, Units.studsToMeters(mount.Z))
			end
			local fz = corner.output.normalForceN
			if fz > 0 then
				fLong += fz * corner.contact.supportDirection:Dot(LANE)
			end
		end
		local vMs = Units.studsToMeters(state.velocity:Dot(LANE))
		local dtSim = state.stepDtSim
		local fl, fr = sus.frontLeft, sus.frontRight
		table.insert(report.samples, {
			x = gateZM - frontZ,
			v = Units.msToKmh(vMs),
			dt = dtSim,
			t = simTime,
			fl = fl ~= nil and onObstacle(fl, obstacleName),
			fr = fr ~= nil and onObstacle(fr, obstacleName),
			flFz = if fl ~= nil then fl.output.normalForceN else 0,
			frFz = if fr ~= nil then fr.output.normalForceN else 0,
		})
		report.wSusLongJ += math.clamp(dtSim, 1 / 240, 1 / 20) * fLong * vMs
		simTime += dtSim
	end)

	return function(): TraceReport
		conn:Disconnect()
		return report
	end
end

return table.freeze(ContactTrace)
