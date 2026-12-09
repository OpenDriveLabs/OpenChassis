--!strict

--- Frame-rate independent throttle: `step(dt)` returns true about once per `intervalSec` of
--- accumulated time. The remainder is carried over (not discarded) so the long-run rate stays
--- exactly 1 / intervalSec at any step size. Pure Luau, runs in Lune.

export type RefreshClock = {
	step: (dt: number) -> boolean,
}

local BOUNDARY_TOLERANCE_SEC = 1e-9

local RefreshClock = {}

function RefreshClock.create(intervalSec: number): RefreshClock
	local accumulated = 0
	local first = true
	return {
		step = function(dt: number): boolean
			if dt == dt and dt > 0 and dt < math.huge then
				accumulated += dt
			end
			if not first and accumulated + BOUNDARY_TOLERANCE_SEC < intervalSec then
				return false
			end
			first = false
			accumulated = math.max(accumulated - intervalSec, 0)
			if accumulated >= intervalSec then
				accumulated %= intervalSec
			end
			return true
		end,
	}
end

return table.freeze(RefreshClock)
