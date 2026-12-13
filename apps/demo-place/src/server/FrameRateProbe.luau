--!strict
-- `ClientFrameRateProbe`: DriveBench-only diagnostic, not in the default run
-- (docs/specs/wheel-contact-edge-force.md §5.4). It samples the client over the
-- `FrameRateVerdict.WINDOWS`: no frame floor, 1/120 s, 1/60 s, 50 ms and no floor again. It passes
-- when all are valid measurements; whether 20 / 60 / 120 FPS (required) and 240 FPS (informational,
-- Amendment 2) qualified is reported separately and never assumed from a nominal setting.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local FrameRateVerdict = require(script.Parent.FrameRateVerdict)

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge
type Window = FrameRateVerdict.Window

local WINDOW_SEC = 3.0

local FrameRateProbe = {}

local function measure(bridge: DriverBridge, floorSec: number): Window
	local started = bridge.startFrameProbe(floorSec)
	local heartbeats, physicsFps = 0, {}
	local t0 = os.clock()
	while os.clock() - t0 < WINDOW_SEC do
		RunService.Heartbeat:Wait()
		heartbeats += 1
		table.insert(physicsFps, Workspace:GetRealPhysicsFPS())
	end
	local wall = os.clock() - t0
	local stats = if started then bridge.stopFrameProbe() else nil
	table.sort(physicsFps)
	return {
		client = stats,
		serverHeartbeats = heartbeats,
		serverWindowSec = wall,
		serverRealPhysicsFps = physicsFps[math.max(1, math.ceil(#physicsFps / 2))] or 0,
	}
end

local function describe(label: string, window: Window): string
	local server = string.format(
		"serverHb=%.1fHz serverPhys=%.1f",
		window.serverHeartbeats / window.serverWindowSec,
		window.serverRealPhysicsFps
	)
	local c = window.client
	if c == nil then
		return string.format("%s{no client stats %s}", label, server)
	end
	local hz = FrameRateVerdict.cadence(c)
	return string.format(
		"%s{wallMean=%.1fHz wallMedian=%.1fHz sim=%.1fHz wall p50/max=%.4f/%.4f "
			.. "dtSim p10/p50/p90=%.4f/%.4f/%.4f intervals=%d span=%.2f/%.2fs %s}",
		label,
		hz.wallMeanHz,
		hz.wallMedianHz,
		hz.simHz,
		c.medianWallDt,
		c.maxWallDt,
		c.p10DtSim,
		c.medianDtSim,
		c.p90DtSim,
		c.wallIntervals,
		c.wallSpanSec,
		c.windowSec,
		server
	)
end

function FrameRateProbe.run(_car: Model, bridge: DriverBridge): ScenarioResult
	bridge.setInput(0, 0, 0, true)
	task.wait(0.5)
	local windows: { [string]: Window } = {}
	local descriptions = {}
	for _, spec in FrameRateVerdict.WINDOWS do
		local window = measure(bridge, spec.floorSec)
		windows[spec.role] = window
		table.insert(descriptions, describe(spec.role, window))
	end
	bridge.clearInput()

	local result = FrameRateVerdict.qualify(windows)
	local parts = {}
	for _, target in FrameRateVerdict.TARGETS do
		local reached = result.reached[tostring(target)]
		table.insert(parts, string.format("%d:%s", target, if reached then "reached" else "not"))
	end
	for _, target in FrameRateVerdict.INFORMATIONAL do
		local reached = result.reached[tostring(target)]
		table.insert(
			parts,
			string.format("%d(info):%s", target, if reached then "reached" else "not")
		)
	end
	local metrics: { [string]: any } = table.clone(windows)
	metrics.qualification = result
	return {
		name = "ClientFrameRateProbe",
		passed = result.measured,
		details = string.format(
			"measurement=%s qualification=%s %s %s",
			if result.measured then "valid" else "invalid",
			result.status,
			table.concat(parts, " "),
			table.concat(descriptions, " ")
		),
		metrics = metrics,
	}
end

return table.freeze(FrameRateProbe)
