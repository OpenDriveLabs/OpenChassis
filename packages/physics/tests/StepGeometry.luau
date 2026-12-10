--!strict
-- Analytic 2D contact geometry for the wheel-contact tests (spec wheel-contact-edge-force §5.1):
-- a circle swept along a direction and a centre ray against axis-aligned boxes, mirroring
-- `WorldRoot:Spherecast` (skips boxes the circle overlaps at its origin) and `WorldRoot:Raycast`.
-- x is forward, y is up.

export type Box = { x0: number, x1: number, y0: number, y1: number }

export type Hit = {
	hit: boolean,
	distance: number,
	nx: number,
	ny: number,
	box: number,
}

local StepGeometry = {}

local function newHit(): Hit
	return { hit = false, distance = math.huge, nx = 0, ny = 1, box = 0 }
end
StepGeometry.newHit = newHit

local function distanceToBox(px: number, py: number, b: Box): number
	local dx = math.max(b.x0 - px, 0, px - b.x1)
	local dy = math.max(b.y0 - py, 0, py - b.y1)
	return math.sqrt(dx * dx + dy * dy)
end
StepGeometry.distanceToBox = distanceToBox

local function inside(px: number, py: number, b: Box): boolean
	return px > b.x0 and px < b.x1 and py > b.y0 and py < b.y1
end
StepGeometry.inside = inside

-- Smallest t >= 0 where the ray (o + d t) meets a circle of radius r at (cx, cy).
local function rayCircle(
	ox: number,
	oy: number,
	dx: number,
	dy: number,
	cx: number,
	cy: number,
	r: number
): number?
	local fx, fy = ox - cx, oy - cy
	local b = fx * dx + fy * dy
	local c = fx * fx + fy * fy - r * r
	local disc = b * b - c
	if disc < 0 then
		return nil
	end
	local t = -b - math.sqrt(disc)
	return if t >= 0 then t else nil
end

-- First contact of a circle swept from (ox, oy) along unit (dx, dy) for at most `maxT`.
function StepGeometry.sweepCircle(
	boxes: { Box },
	ox: number,
	oy: number,
	dx: number,
	dy: number,
	r: number,
	maxT: number,
	out: Hit
): Hit
	out.hit, out.distance, out.box = false, math.huge, 0
	for i, b in boxes do
		if distanceToBox(ox, oy, b) < r then
			continue -- initial overlap: the shapecast skips this part
		end
		local best, nx, ny = math.huge, 0, 1
		-- Faces of the box offset by r (Minkowski sum), each with its face normal.
		if dy < 0 then
			local t = (b.y1 + r - oy) / dy
			local x = ox + dx * t
			if t >= 0 and x >= b.x0 and x <= b.x1 and t < best then
				best, nx, ny = t, 0, 1
			end
		end
		if dx > 0 then
			local t = (b.x0 - r - ox) / dx
			local y = oy + dy * t
			if t >= 0 and y >= b.y0 and y <= b.y1 and t < best then
				best, nx, ny = t, -1, 0
			end
		elseif dx < 0 then
			local t = (b.x1 + r - ox) / dx
			local y = oy + dy * t
			if t >= 0 and y >= b.y0 and y <= b.y1 and t < best then
				best, nx, ny = t, 1, 0
			end
		end
		for _, corner in { { b.x0, b.y1 }, { b.x1, b.y1 }, { b.x0, b.y0 }, { b.x1, b.y0 } } do
			local t = rayCircle(ox, oy, dx, dy, corner[1], corner[2], r)
			if t ~= nil and t < best then
				local cx, cy = ox + dx * t, oy + dy * t
				best, nx, ny = t, (cx - corner[1]) / r, (cy - corner[2]) / r
			end
		end
		if best <= maxT and best < out.distance then
			out.hit, out.distance, out.nx, out.ny, out.box = true, best, nx, ny, i
		end
	end
	return out
end

-- Centre ray from (ox, oy) along unit (dx, dy); boxes containing the origin are skipped.
function StepGeometry.castRay(
	boxes: { Box },
	ox: number,
	oy: number,
	dx: number,
	dy: number,
	maxT: number,
	out: Hit
): Hit
	out.hit, out.distance, out.box = false, math.huge, 0
	for i, b in boxes do
		if inside(ox, oy, b) then
			continue
		end
		local tMin, tMax = 0, maxT
		local nx, ny = 0, 0
		if math.abs(dx) < 1e-12 then
			if ox < b.x0 or ox > b.x1 then
				continue
			end
		else
			local t1, t2 = (b.x0 - ox) / dx, (b.x1 - ox) / dx
			local n1 = -1
			if t1 > t2 then
				t1, t2, n1 = t2, t1, 1
			end
			if t1 > tMin then
				tMin, nx, ny = t1, n1, 0
			end
			tMax = math.min(tMax, t2)
		end
		if math.abs(dy) < 1e-12 then
			if oy < b.y0 or oy > b.y1 then
				continue
			end
		else
			local t1, t2 = (b.y0 - oy) / dy, (b.y1 - oy) / dy
			local n1 = -1
			if t1 > t2 then
				t1, t2, n1 = t2, t1, 1
			end
			if t1 > tMin then
				tMin, nx, ny = t1, 0, n1
			end
			tMax = math.min(tMax, t2)
		end
		if tMin <= tMax and tMin < out.distance and (nx ~= 0 or ny ~= 0) then
			out.hit, out.distance, out.nx, out.ny, out.box = true, tMin, nx, ny, i
		end
	end
	return out
end

return table.freeze(StepGeometry)
