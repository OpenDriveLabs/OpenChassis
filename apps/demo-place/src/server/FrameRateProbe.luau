--!strict
-- `ClientFrameRateProbe`: DriveBench-only diagnostic, not in the default run. It measures which
-- client frame rates this Studio host really reaches (docs/specs/wheel-contact-edge-force.md
-- §5.4): the median client `PreSimulation` deltaTimeSim with no frame floor, with a 50 ms
-- `PreRender` floor (20 FPS) and with no floor again. A rate counts as reached only within ±10 %
-- of its target. It passes when every window returned a measurement; reachability is reported,
-- never assumed from a nominal setting.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DriveManeuvers = require(script.Parent.DriveManeuvers)
local VirtualDriverBridge = require(script.Parent.VirtualDriverBridge)

type ScenarioResult = DriveManeuvers.ManeuverResult
type DriverBridge = DriveManeuvers.DriverBridge
type FrameStats = VirtualDriverBridge.FrameStats

local WINDOW_SEC = 3.0
local TOLERANCE = 0.10
local TARGETS = { 20, 60, 240 }

local FrameRateProbe = {}

local function measure(bridge: DriverBridge, floorSec: number)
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
		serverHeartbeatHz = heartbeats / wall,
		serverRealPhysicsFps = physicsFps[math.max(1, math.ceil(#physicsFps / 2))] or 0,
	}
end

local function describe(label: string, m: any): string
	local c: FrameStats? = m.client
	if c == nil then
		return string.format("%s{no client stats}", label)
	end
	return string.format(
		"%s{fps=%.1f dtSim p10/p50/p90=%.4f/%.4f/%.4f wall p50=%.4f max=%.4f n=%d "
			.. "serverHb=%.1fHz serverPhys=%.1f}",
		label,
		c.measuredFps,
		c.p10DtSim,
		c.medianDtSim,
		c.p90DtSim,
		c.medianWallDt,
		c.maxWallDt,
		c.frames,
		m.serverHeartbeatHz,
		m.serverRealPhysicsFps
	)
end

local function within(fps: number, target: number): boolean
	return math.abs(fps - target) <= TOLERANCE * target
end

function FrameRateProbe.run(_car: Model, bridge: DriverBridge): ScenarioResult
	bridge.setInput(0, 0, 0, true)
	task.wait(0.5)
	local natural = measure(bridge, 0)
	local floored = measure(bridge, 0.05)
	local after = measure(bridge, 0)
	bridge.clearInput()

	local reached: { [string]: boolean } = {}
	local parts = {}
	for _, target in TARGETS do
		local ok = false
		for _, m in { natural, floored, after } do
			if m.client ~= nil and within(m.client.measuredFps, target) then
				ok = true
			end
		end
		reached[tostring(target)] = ok
		table.insert(parts, string.format("%d:%s", target, if ok then "reached" else "unreachable"))
	end
	local measured = natural.client ~= nil and floored.client ~= nil and after.client ~= nil
	return {
		name = "ClientFrameRateProbe",
		passed = measured,
		details = string.format(
			"%s %s %s %s",
			table.concat(parts, " "),
			describe("natural", natural),
			describe("floor50ms", floored),
			describe("naturalAfter", after)
		),
		metrics = {
			natural = natural,
			floor50ms = floored,
			naturalAfter = after,
			reached = reached,
		},
	}
end

return table.freeze(FrameRateProbe)
