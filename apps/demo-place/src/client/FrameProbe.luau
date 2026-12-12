--!strict
-- DriveBench-only client frame-rate measurement (docs/specs/wheel-contact-edge-force.md §5.4).
-- Records the `deltaTimeSim` of every client `PreSimulation` and the wall-clock (`os.clock`)
-- interval between `PreRender` events. An optional frame floor busy-waits in `PreRender` until that
-- much wall time has passed since the previous frame. It never touches settings, but it is not
-- client-only: in a Studio playtest the server `Heartbeat` slows down with it.

local RunService = game:GetService("RunService")

export type FrameStats = {
	simSamples: number,
	medianDtSim: number,
	p10DtSim: number,
	p90DtSim: number,
	wallIntervals: number,
	wallSpanSec: number,
	medianWallDt: number,
	maxWallDt: number,
	windowSec: number,
	frameFloorSec: number,
}

local FrameProbe = {}

local function quantile(sorted: { number }, q: number): number
	local n = #sorted
	if n == 0 then
		return 0
	end
	local i = math.clamp(math.floor(q * (n - 1) + 0.5) + 1, 1, n)
	return sorted[i]
end

-- Starts recording. `frameFloorSec` > 0 holds every client frame to at least that wall time.
-- Returns a stop function that disconnects everything and summarizes the window.
function FrameProbe.start(frameFloorSec: number): () -> FrameStats
	local dtSims: { number } = {}
	local wallDts: { number } = {}
	local t0 = os.clock()
	local lastRender: number? = nil
	local simConn = RunService.PreSimulation:Connect(function(dtSim: number)
		table.insert(dtSims, dtSim)
	end)
	local renderConn = RunService.PreRender:Connect(function()
		local now = os.clock()
		if frameFloorSec > 0 and lastRender ~= nil then
			local deadline = lastRender + frameFloorSec
			while now < deadline do
				now = os.clock()
			end
		end
		if lastRender ~= nil then
			table.insert(wallDts, now - lastRender)
		end
		lastRender = now
	end)

	return function(): FrameStats
		simConn:Disconnect()
		renderConn:Disconnect()
		local windowSec = os.clock() - t0
		local maxWall, wallSpan = 0, 0
		for _, dt in wallDts do
			maxWall = math.max(maxWall, dt)
			wallSpan += dt
		end
		table.sort(dtSims)
		table.sort(wallDts)
		return {
			simSamples = #dtSims,
			medianDtSim = quantile(dtSims, 0.5),
			p10DtSim = quantile(dtSims, 0.1),
			p90DtSim = quantile(dtSims, 0.9),
			wallIntervals = #wallDts,
			wallSpanSec = wallSpan,
			medianWallDt = quantile(wallDts, 0.5),
			maxWallDt = maxWall,
			windowSec = windowSec,
			frameFloorSec = frameFloorSec,
		}
	end
end

return table.freeze(FrameProbe)
