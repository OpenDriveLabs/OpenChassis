--!strict
-- `ObstacleStepCoastMultiFps` (docs/specs/wheel-contact-edge-force.md §5.4): the
-- `ObstacleStepCoastLowSpeed` setup run at measured 120 (reference), 60 and 20 FPS. Each run
-- approaches with no frame floor; at R one client call zeroes the throttle, applies the rate's
-- `PreRender` floor and starts the frame probe, the contact trace and the contact audit. Sampling
-- ends 8 s after G. Opt-in: 120 FPS needs a host with cadence headroom above 120 Hz (on the
-- qualification host, a visible window: `drivebench.ps1 -Show`).

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local FrameRateVerdict = require(script.Parent.FrameRateVerdict)
local MultiFpsVerdict = require(script.Parent.MultiFpsVerdict)
local ObstacleApproach = require(script.Parent.ObstacleApproach)
local ObstacleLaneProbe = require(script.Parent.ObstacleLaneProbe)
local ObstacleTrackBuilder = require(script.Parent.ObstacleTrackBuilder)
local PhysicsAuditor = require(script.Parent.PhysicsAuditor)

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge
type Run = MultiFpsVerdict.Run

local OBSTACLE = "EdgeStep20"
local TARGET_KMH = 6
local SAMPLE_SEC = 8.0
local GATE_Z_M = ObstacleTrackBuilder.FACE_Z_M + ObstacleApproach.GATE_M

local ObstacleMultiFps = {}

type RunRecord = { run: Run, entry: ObstacleApproach.Entry, window: FrameRateVerdict.Window }

local function runAt(car: Model, bridge: DriverBridge, rateHz: number): RunRecord
	local floorSec = FrameRateVerdict.floorFor(rateHz) or 0
	ObstacleLaneProbe.placeBeforeFace(
		car,
		bridge,
		OBSTACLE .. "Pad",
		ObstacleApproach.startM(TARGET_KMH)
	)
	bridge.setInput(0, 0, 0, false)
	local part = ObstacleLaneProbe.refPart(car)
	local released = false
	local entry = ObstacleApproach.drive(car, bridge, part, TARGET_KMH, function()
		released = bridge.release(floorSec, OBSTACLE, GATE_Z_M)
	end)
	local stopAudit = PhysicsAuditor.start(car)
	local peakAbs, heartbeats, physicsFps = 0, 0, {}
	local t0 = os.clock()
	while os.clock() - t0 < SAMPLE_SEC do
		RunService.Heartbeat:Wait()
		heartbeats += 1
		table.insert(physicsFps, Workspace:GetRealPhysicsFPS())
		local _, h = ObstacleLaneProbe.laneKmh(part)
		peakAbs = math.max(peakAbs, h)
	end
	local serverWindowSec = os.clock() - t0
	local trace = bridge.stopTrace()
	local contact = bridge.stopContactAudit()
	local stats = bridge.stopFrameProbe()
	bridge.clearInput()
	local report = stopAudit()
	table.sort(physicsFps)
	local window: FrameRateVerdict.Window = {
		client = stats,
		serverHeartbeats = heartbeats,
		serverWindowSec = serverWindowSec,
		serverRealPhysicsFps = physicsFps[math.max(1, math.ceil(#physicsFps / 2))] or 0,
	}
	local floorOk = stats ~= nil and math.abs(stats.frameFloorSec - floorSec) <= 1e-9
	return {
		entry = entry,
		window = window,
		run = {
			rateHz = rateHz,
			trace = trace,
			own = {
				entryValid = ObstacleApproach.valid(entry),
				measured = released and floorOk and FrameRateVerdict.isValid(window),
				rateReached = FrameRateVerdict.reaches(window, rateHz),
				nanDetected = report.nanDetected,
				maxHeightGainM = report.maxHeightGainM,
				maxVerticalVelMs = report.maxVerticalVelMs,
				maxGroundPenetrationM = report.maxGroundPenetrationM,
				minUpY = report.minUpY,
				driveImpulseNms = if contact ~= nil
					then contact.positiveDriveImpulseNms
					else math.huge,
				peakAbsKmh = peakAbs,
				gateKmh = entry.gateKmh,
			},
		},
	}
end

local function segmentText(segs: MultiFpsVerdict.Segments, key: string): string
	local parts = {}
	local function bracket(a: number, b: number): string
		return string.format("[%.3f,%.3f]m (width %.3fm)", a, b, b - a)
	end
	if segs.initialLoss ~= nil then
		table.insert(parts, "open-" .. bracket(segs.initialLoss.a, segs.initialLoss.b))
	end
	for _, s in segs.closed do
		table.insert(
			parts,
			string.format(
				"%s-%s %.3f-%.3fs",
				bracket(s.onA, s.onB),
				bracket(s.offA, s.offB),
				s.minS,
				s.maxS
			)
		)
	end
	if segs.finalOnset ~= nil then
		table.insert(parts, bracket(segs.finalOnset.a, segs.finalOnset.b) .. "-open")
	end
	if #parts == 0 then
		return key .. (if segs.open then ":open" else ":none")
	end
	return key .. ":" .. table.concat(parts, ",")
end

local function describe(rec: RunRecord, res: MultiFpsVerdict.RunResult): (string, { [string]: any })
	local tr = rec.run.trace
	local stats = rec.window.client
	local hz = if stats ~= nil then FrameRateVerdict.cadence(stats) else nil
	local samples = if tr ~= nil then tr.samples else {}
	local frontLeft = MultiFpsVerdict.segments(samples, "fl")
	local frontRight = MultiFpsVerdict.segments(samples, "fr")
	local exit = MultiFpsVerdict.speedAt(samples, MultiFpsVerdict.LIMITS.exitM)
	local text = string.format(
		"%d{verdict=%s own=%s comparison=%s cadence=%s entry{%s} n=%d trace=%s Wsus,long=%.1fJ exit@7m=%s common=%s %s %s%s%s}",
		rec.run.rateHz,
		res.verdict,
		res.ownVerdict,
		res.comparison or "reference",
		if hz
			then string.format("%.1f/%.1f/%.1fHz", hz.wallMeanHz, hz.wallMedianHz, hz.simHz)
			else "none",
		ObstacleApproach.describe(rec.entry),
		#samples,
		if tr == nil
			then "none"
			elseif tr.broken then "broken:" .. (tr.brokenReason or "?")
			else "ok",
		if tr ~= nil then tr.wSusLongJ else 0 / 0,
		if exit ~= nil then string.format("%.2fkm/h", exit) else "n/a",
		if res.commonM ~= nil then string.format("%.2fm", res.commonM) else "unavailable",
		segmentText(frontLeft, "fl"),
		segmentText(frontRight, "fr"),
		if #res.reasons > 0 then " reasons=" .. table.concat(res.reasons, "; ") else "",
		if #res.notes > 0 then " notes=" .. table.concat(res.notes, "; ") else ""
	)
	return text,
		{
			verdict = res.verdict,
			ownVerdict = res.ownVerdict,
			comparison = res.comparison,
			reasons = res.reasons,
			notes = res.notes,
			cadence = hz,
			frames = stats,
			serverHeartbeatHz = rec.window.serverHeartbeats / rec.window.serverWindowSec,
			serverRealPhysicsFps = rec.window.serverRealPhysicsFps,
			entry = rec.entry,
			own = rec.run.own,
			wSusLongJ = if tr ~= nil then tr.wSusLongJ else nil,
			exitKmh = exit,
			commonM = res.commonM,
			samples = #samples,
			traceBrokenReason = if tr ~= nil then tr.brokenReason else nil,
			frontLeft = frontLeft,
			frontRight = frontRight,
			peakFrontLeftN = MultiFpsVerdict.peakFz(samples, "fl"),
			peakFrontRightN = MultiFpsVerdict.peakFz(samples, "fr"),
		}
end

function ObstacleMultiFps.run(car: Model, bridge: DriverBridge): ScenarioResult
	local records: { RunRecord } = {}
	local runs: { Run } = {}
	for _, rate in MultiFpsVerdict.RATES do
		local rec = runAt(car, bridge, rate)
		table.insert(records, rec)
		table.insert(runs, rec.run)
	end
	local result = MultiFpsVerdict.judge(runs)
	local parts, metrics = {}, {}
	for i, rec in records do
		local text, m = describe(rec, result.runs[i])
		table.insert(parts, text)
		metrics[tostring(rec.run.rateHz)] = m
	end
	return {
		name = "ObstacleStepCoastMultiFps",
		passed = result.passed,
		details = string.format(
			"reference=%d %s",
			MultiFpsVerdict.REFERENCE_HZ,
			table.concat(parts, " ")
		),
		metrics = metrics,
	}
end

return table.freeze(ObstacleMultiFps)
