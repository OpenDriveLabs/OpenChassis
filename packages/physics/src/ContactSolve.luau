--!strict
--!native
--!optimize 2

-- Combines a wheel's contact candidates into one suspension output
-- (docs/specs/wheel-contact-edge-force.md §3.3).

local Suspension = require("./Suspension")
local WheelContact = require("./WheelContact")

type ContactCandidate = WheelContact.ContactCandidate
type CornerCalibration = Suspension.CornerCalibration
type CornerInput = Suspension.CornerInput
type CornerOutput = Suspension.CornerOutput
type SuspensionCornerTune = Suspension.SuspensionCornerTune

local ContactSolve = {}

local candidateInput: CornerInput = {
	grounded = true,
	hitDistanceMeters = 0,
	compressionVelocityMs = 0,
	surfaceNormalDotUp = 1,
}
local candidateOut: CornerOutput = {
	grounded = false,
	bottomedOut = false,
	compressionMeters = 0,
	compressionRatio = 0,
	wheelTravelMeters = 0,
	springForceN = 0,
	damperForceN = 0,
	bumpStopForceN = 0,
	normalForceN = 0,
	normalImpulseNs = 0,
	supportWeight = 0,
}

local function copyOutput(src: CornerOutput, dst: CornerOutput)
	dst.grounded = src.grounded
	dst.bottomedOut = src.bottomedOut
	dst.compressionMeters = src.compressionMeters
	dst.compressionRatio = src.compressionRatio
	dst.wheelTravelMeters = src.wheelTravelMeters
	dst.springForceN = src.springForceN
	dst.damperForceN = src.damperForceN
	dst.bumpStopForceN = src.bumpStopForceN
	dst.normalForceN = src.normalForceN
	dst.normalImpulseNs = src.normalImpulseNs
	dst.supportWeight = src.supportWeight
end

-- Combines up to `count` contact candidates: the load is the largest weighted solver load over
-- SUPPORTED candidates, which keeps it continuous when surfaces compete; travel and compression
-- come from the first contact (smallest travel). Writes each candidate's state and weight.
-- Returns the corner state, the first-contact index and the load index (0 if none).
function ContactSolve.solveCandidatesInto(
	cal: CornerCalibration,
	tune: SuspensionCornerTune,
	candidates: { ContactCandidate },
	count: number,
	compressionVelocityMs: number,
	dt: number,
	out: CornerOutput
): (number, number, number)
	local restLen = math.max(tune.restLengthMeters, 0.01)
	local cornerState = WheelContact.AIRBORNE
	local bestIdx, firstIdx = 0, 0
	local bestForce, bestTravel, firstTravel = -1, math.huge, math.huge
	candidateInput.compressionVelocityMs = compressionVelocityMs
	for j = 1, count do
		local cand = candidates[j]
		local travel = cand.hitDistanceMeters
		local state, weight = WheelContact.classify(cand.normalDotUp, travel, restLen)
		cand.state, cand.weight = state, weight
		if state == WheelContact.SUPPORTED then
			cornerState = WheelContact.SUPPORTED
			candidateInput.hitDistanceMeters = travel
			candidateInput.surfaceNormalDotUp = cand.normalDotUp
			Suspension.solveCornerInto(cal, tune, candidateInput, dt, candidateOut)
			local force = candidateOut.normalForceN
			if force > bestForce or (force == bestForce and travel < bestTravel) then
				bestForce, bestTravel, bestIdx = force, travel, j
				copyOutput(candidateOut, out)
			end
			if travel < firstTravel then
				firstTravel, firstIdx = travel, j
			end
		elseif state == WheelContact.BLOCKED and cornerState == WheelContact.AIRBORNE then
			cornerState = WheelContact.BLOCKED
		end
	end

	if bestIdx == 0 then
		candidateInput.grounded = false
		Suspension.solveCornerInto(cal, tune, candidateInput, dt, out)
		candidateInput.grounded = true
		return cornerState, 0, 0
	end
	out.compressionMeters = math.clamp(restLen - firstTravel, 0, restLen)
	out.compressionRatio = out.compressionMeters / restLen
	out.wheelTravelMeters = math.clamp(firstTravel, 0, restLen)
	out.bottomedOut = firstTravel <= 0.005
	return cornerState, firstIdx, bestIdx
end

return table.freeze(ContactSolve)
