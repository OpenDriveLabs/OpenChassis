--!strict
--!native
--!optimize 2

-- Geometry-aware suspension kinematics (pure SI, zero hot-path allocations).
-- Sources: docs/research/03-suspension/01-fundamentals-and-formulas.md,
-- 02-suspension-catalog.md, and 03-simulation-by-type.md.

export type SuspensionType = "DoubleWishbone" | "MacPherson" | "MultiLink" | "SolidAxle"

export type KinematicsConfig = {
	suspensionType: SuspensionType,
	fvsaLengthM: number,
	camberQuadRadPerM2: number,
	staticCamberRad: number,
	staticToeRad: number,
	toeGainRadPerM: number,
	toeQuadRadPerM2: number,
	toeComplianceRadPerN: number,
	rollSteerGain: number,
	armLengthM: number,
	trackWidthM: number,
	springSpacingM: number,
	panhardLengthM: number,
	rcHeightDesignM: number,
	rcHeightGain: number,
	motionRatioDesign: number,
	motionRatioGainPerM: number,
	progressiveRatePerM: number,
	wheelbaseM: number,
	cgHeightM: number,
	antiDiveTanDesign: number,
	antiSquatTanDesign: number,
	antiAngleGainPerM: number,
	brakeShare: number,
}

export type KinematicsInput = {
	travelMeters: number, -- > 0 bump compression, < 0 droop from design ride height
	oppositeTravelMeters: number, -- opposite wheel on same axle (SolidAxle coupling)
	isLeft: boolean,
	lateralForceN: number, -- chassis +X rightward force (MultiLink compliance steer)
	longitudinalForceN: number, -- > 0 drive, < 0 brake (anti-dive / anti-squat)
}

export type KinematicsOutput = {
	camberRad: number, -- intrinsic (< 0 = top leans inward)
	chassisCamberRad: number, -- chassis Z-axis signed (matches Suspension.computeDynamicCamberRad)
	toeRad: number, -- intrinsic (> 0 = toe-in)
	chassisToeRad: number, -- signed steer offset (+ = right turn around +Y)
	trackScrubMeters: number, -- half-track delta (> 0 widens)
	lateralOffsetMeters: number, -- signed chassis +X contact patch shift
	rollCenterHeightM: number,
	rollCenterShiftM: number,
	motionRatio: number,
	progressiveSpringFactor: number,
	antiDiveRatio: number,
	antiSquatRatio: number,
	antiPitchForceN: number,
	axleRollRad: number,
}

export type SolidAxleState = {
	centerHeightM: number,
	centerVelMs: number,
	rollAngleRad: number,
	rollVelRadSec: number,
}

export type SolidAxleParams = {
	massKg: number,
	rollInertiaKgm2: number,
	trackWidthM: number,
	springSpacingM: number,
	gravityMs2: number,
}

local MAX_TRAVEL_M = 1.0
local MAX_TAN_ANGLE = 0.65

local function sanitize(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function computeArmScrub(armLen: number, travel: number): number
	local safeArm = math.max(armLen, 0.05)
	local clamped = math.clamp(travel, -safeArm * 0.95, safeArm * 0.95)
	return math.sqrt(math.max(0, safeArm * safeArm - clamped * clamped)) - safeArm
end

local DOUBLE_WISHBONE: KinematicsConfig = table.freeze({
	suspensionType = "DoubleWishbone" :: SuspensionType,
	fvsaLengthM = 2.4,
	camberQuadRadPerM2 = -0.35,
	staticCamberRad = math.rad(-1.2),
	staticToeRad = math.rad(0.05),
	toeGainRadPerM = 0.015,
	toeQuadRadPerM2 = 0.08,
	toeComplianceRadPerN = 0,
	rollSteerGain = 0,
	armLengthM = 0.42,
	trackWidthM = 1.56,
	springSpacingM = 1.56,
	panhardLengthM = 0,
	rcHeightDesignM = 0.075,
	rcHeightGain = 1.10,
	motionRatioDesign = 0.68,
	motionRatioGainPerM = 0.28,
	progressiveRatePerM = 0.60,
	wheelbaseM = 2.70,
	cgHeightM = 0.48,
	antiDiveTanDesign = 0.085,
	antiSquatTanDesign = 0.065,
	antiAngleGainPerM = 0.15,
	brakeShare = 0.65,
})

local function buildPresets()
	local mp = table.clone(DOUBLE_WISHBONE)
	mp.suspensionType = "MacPherson"
	mp.fvsaLengthM, mp.camberQuadRadPerM2, mp.staticCamberRad = 4.2, 2.40, math.rad(-0.6)
	mp.toeGainRadPerM, mp.toeQuadRadPerM2, mp.armLengthM = -0.035, 0.22, 0.36
	mp.rcHeightDesignM, mp.rcHeightGain = 0.080, 2.10
	mp.motionRatioDesign, mp.motionRatioGainPerM = 0.95, 0.05
	mp.cgHeightM, mp.antiDiveTanDesign, mp.antiSquatTanDesign = 0.54, 0.060, 0

	local ml = table.clone(DOUBLE_WISHBONE)
	ml.suspensionType = "MultiLink"
	ml.fvsaLengthM, ml.camberQuadRadPerM2, ml.staticCamberRad = 2.6, -0.20, math.rad(-1.5)
	ml.staticToeRad, ml.toeGainRadPerM, ml.toeComplianceRadPerN = math.rad(0.15), 0.055, 1.5e-6
	ml.rcHeightDesignM, ml.rcHeightGain, ml.motionRatioDesign = 0.110, 1.05, 0.78
	ml.antiDiveTanDesign, ml.antiSquatTanDesign, ml.brakeShare = 0.040, 0.080, 0.35

	local sa = table.clone(DOUBLE_WISHBONE)
	sa.suspensionType = "SolidAxle"
	sa.staticCamberRad, sa.staticToeRad, sa.rollSteerGain = 0, 0, 0.08
	sa.trackWidthM, sa.springSpacingM, sa.panhardLengthM = 1.62, 1.12, 1.15
	sa.rcHeightDesignM, sa.rcHeightGain = 0.280, 0.65
	sa.motionRatioDesign, sa.motionRatioGainPerM = 1.00, 0
	sa.wheelbaseM, sa.cgHeightM = 2.85, 0.62
	sa.antiDiveTanDesign, sa.antiSquatTanDesign, sa.brakeShare = 0, 0.145, 0.30

	return table.freeze({
		DoubleWishbone = DOUBLE_WISHBONE,
		MacPherson = table.freeze(mp),
		MultiLink = table.freeze(ml),
		SolidAxle = table.freeze(sa),
	})
end

local SuspensionKinematics = {}
SuspensionKinematics.PRESETS = buildPresets()

function SuspensionKinematics.newOutput(): KinematicsOutput
	return {
		camberRad = 0,
		chassisCamberRad = 0,
		toeRad = 0,
		chassisToeRad = 0,
		trackScrubMeters = 0,
		lateralOffsetMeters = 0,
		rollCenterHeightM = 0,
		rollCenterShiftM = 0,
		motionRatio = 1,
		progressiveSpringFactor = 1,
		antiDiveRatio = 0,
		antiSquatRatio = 0,
		antiPitchForceN = 0,
		axleRollRad = 0,
	}
end

function SuspensionKinematics.solveCornerInto(
	cfg: KinematicsConfig,
	input: KinematicsInput,
	out: KinematicsOutput
)
	local travel = math.clamp(sanitize(input.travelMeters, 0), -MAX_TRAVEL_M, MAX_TRAVEL_M)
	local opp =
		math.clamp(sanitize(input.oppositeTravelMeters, travel), -MAX_TRAVEL_M, MAX_TRAVEL_M)
	local fy, fx = sanitize(input.lateralForceN, 0), sanitize(input.longitudinalForceN, 0)
	local isLeft, sType = input.isLeft, cfg.suspensionType
	local sideSign = if isLeft then -1 else 1
	local track = math.max(sanitize(cfg.trackWidthM, 1.5), 0.25)
	local camberRad, toeRad, trackScrub, lateralOffset, rcRef, axleRollRad = 0, 0, 0, 0, travel, 0

	if sType == "SolidAxle" then
		local tL, tR = if isLeft then travel else opp, if isLeft then opp else travel
		axleRollRad = math.atan2(tL - tR, track)
		local heave = 0.5 * (tL + tR)
		camberRad = sanitize(cfg.staticCamberRad, 0) + sideSign * axleRollRad
		toeRad = sanitize(cfg.staticToeRad, 0)
			+ sideSign * sanitize(cfg.rollSteerGain, 0) * axleRollRad
		local panLen, panShift = sanitize(cfg.panhardLengthM, 0), 0
		if panLen > 0.05 then
			local sinB = math.clamp(heave / panLen, -0.95, 0.95)
			panShift = panLen * (1 - math.sqrt(math.max(0, 1 - sinB * sinB)))
		end
		trackScrub, lateralOffset, rcRef = sideSign * panShift, panShift, heave
	else
		local fvsa = math.max(math.abs(sanitize(cfg.fvsaLengthM, 2.5)), 0.25)
		local t2 = travel * travel
		camberRad = sanitize(cfg.staticCamberRad, 0)
			- travel / fvsa
			+ sanitize(cfg.camberQuadRadPerM2, 0) * t2
		toeRad = sanitize(cfg.staticToeRad, 0)
			+ sanitize(cfg.toeGainRadPerM, 0) * travel
			+ sanitize(cfg.toeQuadRadPerM2, 0) * t2
		if sType == "MultiLink" then
			toeRad += sanitize(cfg.toeComplianceRadPerN, 0) * (-sideSign * fy)
		end
		trackScrub = computeArmScrub(sanitize(cfg.armLengthM, 0.4), travel)
		lateralOffset = sideSign * trackScrub
	end

	local rcShift = -sanitize(cfg.rcHeightGain, 1.0) * rcRef
	local rcHeight = sanitize(cfg.rcHeightDesignM, 0.08) + rcShift
	local mr0 = math.clamp(sanitize(cfg.motionRatioDesign, 1.0), 0.25, 1.5)
	local mr = math.clamp(mr0 + sanitize(cfg.motionRatioGainPerM, 0) * travel, 0.25, 1.5)
	local prog = 1 + math.max(0, sanitize(cfg.progressiveRatePerM, 0)) * math.max(0, travel)
	local mrRatio = mr / mr0
	local geomScale = math.max(sanitize(cfg.wheelbaseM, 2.7), 0.5)
		/ math.max(sanitize(cfg.cgHeightM, 0.5), 0.1)
	local aDelta = sanitize(cfg.antiAngleGainPerM, 0) * travel
	local tanDive =
		math.clamp(sanitize(cfg.antiDiveTanDesign, 0) + aDelta, -MAX_TAN_ANGLE, MAX_TAN_ANGLE)
	local tanSquat =
		math.clamp(sanitize(cfg.antiSquatTanDesign, 0) + aDelta, -MAX_TAN_ANGLE, MAX_TAN_ANGLE)

	out.camberRad, out.chassisCamberRad = camberRad, if isLeft then -camberRad else camberRad
	out.toeRad, out.chassisToeRad = toeRad, if isLeft then toeRad else -toeRad
	out.trackScrubMeters, out.lateralOffsetMeters = trackScrub, lateralOffset
	out.rollCenterHeightM, out.rollCenterShiftM = rcHeight, rcShift
	out.motionRatio, out.progressiveSpringFactor = mr, math.max(0.1, mrRatio * mrRatio * prog)
	out.antiDiveRatio = tanDive * geomScale * math.clamp(sanitize(cfg.brakeShare, 0.5), 0, 1)
	out.antiSquatRatio, out.axleRollRad = tanSquat * geomScale, axleRollRad
	out.antiPitchForceN = if fx < 0 then -fx * tanDive else fx * tanSquat
end

function SuspensionKinematics.solveCorner(
	cfg: KinematicsConfig,
	input: KinematicsInput
): KinematicsOutput
	local out = SuspensionKinematics.newOutput()
	SuspensionKinematics.solveCornerInto(cfg, input, out)
	return out
end

function SuspensionKinematics.computeRollStiffnessNmRad(
	cfg: KinematicsConfig,
	wheelRateNm: number,
	arbStiffnessNm: number
): number
	local kW, kA = math.max(sanitize(wheelRateNm, 0), 0), math.max(sanitize(arbStiffnessNm, 0), 0)
	local track = math.max(sanitize(cfg.trackWidthM, 1.5), 0.25)
	if cfg.suspensionType == "SolidAxle" then
		local spacing = math.clamp(sanitize(cfg.springSpacingM, track), 0.2, track)
		return 0.5 * kW * spacing * spacing + kA * track * track
	end
	return track * track * (0.5 * kW + kA)
end

-- 2-DOF solid-axle semi-implicit Euler step (03-suspension/03 §6.2); returns (zLeftM, zRightM).
function SuspensionKinematics.stepSolidAxle(
	state: SolidAxleState,
	params: SolidAxleParams,
	tireForceLeftN: number,
	tireForceRightN: number,
	springForceLeftN: number,
	springForceRightN: number,
	dt: number
): (number, number)
	local safeDt = sanitize(dt, 0)
	local track = math.max(sanitize(params.trackWidthM, 1.5), 0.25)
	local halfTrack = track * 0.5
	if safeDt <= 0 then
		local z0, th0 = sanitize(state.centerHeightM, 0), sanitize(state.rollAngleRad, 0)
		return z0 - th0 * halfTrack, z0 + th0 * halfTrack
	end
	local mass, inertia =
		math.max(sanitize(params.massKg, 40), 1),
		math.max(sanitize(params.rollInertiaKgm2, 10), 0.5)
	local halfSpace = math.clamp(sanitize(params.springSpacingM, track), 0.2, track) * 0.5
	local fL, fR = sanitize(tireForceLeftN, 0), sanitize(tireForceRightN, 0)
	local sL, sR = sanitize(springForceLeftN, 0), sanitize(springForceRightN, 0)
	local fz = (fL + fR) - (sL + sR) - mass * math.max(sanitize(params.gravityMs2, 9.80665), 0)
	local mx = (fR - fL) * halfTrack - (sR - sL) * halfSpace
	state.centerVelMs = sanitize(state.centerVelMs, 0) + (fz / mass) * safeDt
	state.rollVelRadSec = sanitize(state.rollVelRadSec, 0) + (mx / inertia) * safeDt
	state.centerHeightM = sanitize(state.centerHeightM, 0) + state.centerVelMs * safeDt
	state.rollAngleRad = sanitize(state.rollAngleRad, 0) + state.rollVelRadSec * safeDt
	return state.centerHeightM - state.rollAngleRad * halfTrack,
		state.centerHeightM + state.rollAngleRad * halfTrack
end

return table.freeze(SuspensionKinematics)
