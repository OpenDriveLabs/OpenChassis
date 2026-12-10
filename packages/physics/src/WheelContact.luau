--!strict
--!native
--!optimize 2

-- Wheel contact support weights and force direction (docs/specs/wheel-contact-edge-force.md §3.3).
-- Direction: the supporting face normal from a short world-down probe (rev. 3; the strut axis of
-- rev. 2 pumped horizontal energy through pitch, see docs/learnings).
-- Pure SI: a candidate is a wheel-centre sweep with travel `h` (m above full droop is `L - h`)
-- and `c = normal·up`. Weights are continuity guards, not physical laws.

export type ContactCandidate = {
	hitDistanceMeters: number,
	normalDotUp: number,
	-- Written by `ContactSolve.solveCandidatesInto`: AIRBORNE, SUPPORTED or BLOCKED.
	state: number,
	weight: number,
}

local WheelContact = {}

WheelContact.AIRBORNE = 0
WheelContact.SUPPORTED = 1
WheelContact.BLOCKED = 2

WheelContact.C_MIN = 0.25
WheelContact.C_FULL = 0.50
WheelContact.OVER_TRAVEL_M = 0.15
WheelContact.OVER_TRAVEL_FADE_M = 0.05
WheelContact.TIRE_SPRING_FLOOR = 0.35

local C_MIN = WheelContact.C_MIN
local C_SPAN = WheelContact.C_FULL - WheelContact.C_MIN
local OVER_TRAVEL_M = WheelContact.OVER_TRAVEL_M
local OVER_TRAVEL_FADE_M = WheelContact.OVER_TRAVEL_FADE_M

-- w_c(c): 0 at or below C_MIN, 1 at or above C_FULL, linear between. NaN gives 0.
function WheelContact.normalWeight(normalDotUp: number): number
	if normalDotUp ~= normalDotUp then
		return 0
	end
	return math.clamp((normalDotUp - C_MIN) / C_SPAN, 0, 1)
end

-- w_e(h): fades support out between 0.10 and 0.15 m of travel above the mount.
function WheelContact.envelopeWeight(travelMeters: number): number
	if travelMeters ~= travelMeters then
		return 0
	end
	return math.clamp((travelMeters + OVER_TRAVEL_M) / OVER_TRAVEL_FADE_M, 0, 1)
end

function WheelContact.candidateWeight(normalDotUp: number, travelMeters: number): number
	return WheelContact.normalWeight(normalDotUp) * WheelContact.envelopeWeight(travelMeters)
end

-- Classifies one candidate: SUPPORTED iff weight > 0 and the travel is within the rest length,
-- BLOCKED iff within the rest length with zero weight, AIRBORNE otherwise.
function WheelContact.classify(
	normalDotUp: number,
	travelMeters: number,
	restLengthMeters: number
): (number, number)
	if travelMeters ~= travelMeters or travelMeters > restLengthMeters then
		return WheelContact.AIRBORNE, 0
	end
	local w = WheelContact.candidateWeight(normalDotUp, travelMeters)
	if w > 0 then
		return WheelContact.SUPPORTED, w
	end
	return WheelContact.BLOCKED, 0
end

-- Support-face probe: a ray along world -Y, PROBE_LENGTH_M long, from PROBE_RISE_M above the
-- contact point and PROBE_INSET_M further from the wheel centre (horizontally).
WheelContact.PROBE_INSET_M = 0.01
WheelContact.PROBE_RISE_M = 0.05
WheelContact.PROBE_LENGTH_M = 0.10
local HORIZONTAL_EPS_M = 1e-3

-- Probe origin for the contact point `p` of a wheel centred at `c` (world frame, m). A contact
-- under the centre gets no inset; it is still probed, because a sphere resting on a corner reports
-- the edge-to-centre vector even when that vector is almost vertical.
function WheelContact.probeOrigin(
	px: number,
	py: number,
	pz: number,
	cx: number,
	cz: number
): (number, number, number)
	local dx, dz = px - cx, pz - cz
	local len = math.sqrt(dx * dx + dz * dz)
	local oy = py + WheelContact.PROBE_RISE_M
	if len < HORIZONTAL_EPS_M then
		return px, oy, pz
	end
	local k = WheelContact.PROBE_INSET_M / len
	return px + dx * k, oy, pz + dz * k
end

-- Unit direction of the suspension force: the supporting face normal when it can carry load,
-- world up otherwise. Never the edge-to-centre vector of a sphere hit on a corner.
function WheelContact.supportDirection(
	faceFound: boolean,
	nx: number,
	ny: number,
	nz: number
): (number, number, number)
	if not faceFound or not (ny > C_MIN) then
		return 0, 1, 0
	end
	local len = math.sqrt(nx * nx + ny * ny + nz * nz)
	return nx / len, ny / len, nz / len
end

-- Suspension force vector (N) along the unit support direction.
function WheelContact.forceVector(
	dirX: number,
	dirY: number,
	dirZ: number,
	normalForceN: number
): (number, number, number)
	return dirX * normalForceN, dirY * normalForceN, dirZ * normalForceN
end

-- Tire normal load: the suspension load, floored by a weighted share of the spring force so a
-- rebounding wheel keeps grip; reaches 0 together with the support weight.
function WheelContact.tireLoadN(
	normalForceN: number,
	supportWeight: number,
	springForceN: number
): number
	return math.max(normalForceN, WheelContact.TIRE_SPRING_FLOOR * supportWeight * springForceN)
end

-- Anti-roll bar transfer scale: a corner without support neither gives nor receives load.
function WheelContact.arbScale(leftWeight: number, rightWeight: number): number
	return math.clamp(math.min(leftWeight, rightWeight), 0, 1)
end

-- ARB transfer (N, + moves load from right to left): the raw force is first clamped to the donor
-- load, then scaled by `arbScale` (spec §3.3), so a weak support never empties the donor.
function WheelContact.arbTransferN(
	rawArbN: number,
	leftLoadN: number,
	rightLoadN: number,
	leftWeight: number,
	rightWeight: number
): number
	local donor = if rawArbN >= 0 then rightLoadN else leftLoadN
	local clamped = math.clamp(rawArbN, -donor, donor)
	return clamped * WheelContact.arbScale(leftWeight, rightWeight)
end

-- Cosine used to classify a candidate: the smaller of normal·strut-up and normal·world-up. A face
-- that is vertical in the world (n_y = 0) can never carry load, even when a tilted chassis makes
-- normal·strut-up large; an edge with a reachable top keeps n_y > 0 and stays supported.
function WheelContact.supportCosine(normalDotUp: number, normalWorldY: number): number
	if normalDotUp ~= normalDotUp or normalWorldY ~= normalWorldY then
		return 0
	end
	return math.min(normalDotUp, normalWorldY)
end

return table.freeze(WheelContact)
