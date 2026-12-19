--!strict
--!native
--!optimize 2

-- Implicit-Euler carcass relaxation, low-speed standstill damping with total-force
-- friction clamp (<= mu * Fz), and >= 4 substep wheel coupling (04-tires/06, quarter-car-wheel-test).

export type RelaxationParams = {
	radius: number,
	verticalStiffness: number,
	slipStiffnessX: number,
	corneringStiffness: number,
	muPeak: number,
	muSlideRatio: number,
	loadSensitivity: number,
	nominalLoad: number,
	relaxX: number,
	relaxY: number,
	rollingResistance: number,
	wheelInertia: number,
	lowSpeedDamping: number,
	lowSpeedFadeStart: number,
	lowSpeedFadeEnd: number,
}

export type RelaxationState = {
	defX: number,
	defY: number,
	omega: number,
}

export type WheelStepInput = {
	vx: number,
	vy: number,
	fz: number,
	muScale: number,
	crrScale: number,
	driveTorque: number,
	brakeTorque: number,
	substeps: number?,
}

export type WheelStepOutput = {
	fx: number,
	fy: number,
	maxSaturation: number,
	effectiveSlipX: number,
	effectiveSlipY: number,
	omega: number,
}

type P = RelaxationParams
type S = RelaxationState

local MIN_RELAX, MIN_SUBSTEPS, MAX_SUBSTEPS = 1e-4, 4, 64

-- v3-corrected Sedan preset synchronized with quarter-car-wheel-test.js (LFZO = 0.81).
local SEDAN_PARAMS: RelaxationParams = table.freeze({
	radius = 0.344,
	verticalStiffness = 280835,
	slipStiffnessX = 114000,
	corneringStiffness = 77000,
	muPeak = 1.07,
	muSlideRatio = 0.80,
	loadSensitivity = -0.22,
	nominalLoad = 4850,
	relaxX = 1.00,
	relaxY = 0.54,
	rollingResistance = 0.010,
	wheelInertia = 1.0,
	lowSpeedDamping = 7300,
	lowSpeedFadeStart = 1.0,
	lowSpeedFadeEnd = 3.0,
})

local function isFinite(x: number): boolean
	return x - x == 0
end

local function safeRelax(r: number): number
	return math.max(if r - r == 0 then r else MIN_RELAX, MIN_RELAX)
end

local function sanitizeState(s: S)
	s.defX = if s.defX - s.defX == 0 then s.defX else 0
	s.defY = if s.defY - s.defY == 0 then s.defY else 0
	s.omega = if s.omega - s.omega == 0 then s.omega else 0
end

local function smoothstep(edge0: number, edge1: number, x: number): number
	if edge1 <= edge0 then
		return if x >= edge1 then 1 else 0
	end
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function effectiveMu(p: P, fz: number, muScale: number): number
	if (fz - fz) + (muScale - muScale) ~= 0 or fz <= 0 or muScale <= 0 then
		return 0
	end
	local fz0 = math.max(p.nominalLoad, 1)
	local dfz = (fz - fz0) / fz0
	return math.max(0, p.muPeak * math.max(0.3, 1 + p.loadSensitivity * dfz) * muScale)
end

-- Implicit Euler update of u' = -vsx - (|vx| / sigmaX) * u (same for v with vy, sigmaY).
-- Unconditionally stable for any dt > 0; returns effective slips (sx ~= kappa, sy ~= tan alpha).
local function stepDef(p: P, s: S, vx: number, vsx: number, vy: number, h: number): (number, number)
	local sigX, sigY = safeRelax(p.relaxX), safeRelax(p.relaxY)
	sanitizeState(s)
	if (h - h) + (vx - vx) + (vsx - vsx) + (vy - vy) ~= 0 or h <= 0 then
		return s.defX / sigX, s.defY / sigY
	end
	local absVx = math.abs(vx)
	s.defX = (s.defX - vsx * h) / (1 + (absVx * h) / sigX)
	s.defY = (s.defY - vy * h) / (1 + (absVx * h) / sigY)
	return s.defX / sigX, s.defY / sigY
end

-- Clamps carcass deflection to the brush saturation envelope (3 * mu * Fz).
local function clampDef(p: P, s: S, fz: number, mu: number)
	if (fz - fz) + (mu - mu) ~= 0 or fz <= 0 or mu <= 0 then
		s.defX, s.defY = 0, 0
		return
	end
	local sigX, sigY = safeRelax(p.relaxX), safeRelax(p.relaxY)
	local fx, fy = p.slipStiffnessX * s.defX / sigX, p.corneringStiffness * s.defY / sigY
	local norm, limit = math.sqrt(fx * fx + fy * fy), 3 * mu * fz
	if norm > limit and norm > 1e-12 then
		local k = limit / norm
		s.defX, s.defY = s.defX * k, s.defY * k
	end
end

-- Anisotropic parabolic brush force with post-peak sliding drop and slip-velocity direction blend.
local function brush(p: P, fz: number, ms: number, sx: number, sy: number, vsx: number, vsy: number)
	if (fz - fz) + (sx - sx) + (sy - sy) + (vsx - vsx) + (vsy - vsy) ~= 0 or fz <= 0 then
		return 0, 0, 0
	end
	local mu0 = effectiveMu(p, fz, ms)
	if mu0 <= 0 then
		return 0, 0, 0
	end
	local fxLin, fyLin = p.slipStiffnessX * sx, p.corneringStiffness * sy
	local fLin = math.sqrt(fxLin * fxLin + fyLin * fyLin)
	if fLin < 1e-9 then
		return 0, 0, 0
	end
	local u = fLin / (3 * mu0 * fz)
	local slide, w = smoothstep(0, 1, u), 1 - math.min(u, 1)
	local force = (mu0 + (mu0 * p.muSlideRatio - mu0) * slide) * fz * (1 - w * w * w)
	local dx, dy, vs = fxLin / fLin, fyLin / fLin, math.sqrt(vsx * vsx + vsy * vsy)
	if vs > 1e-3 then
		dx, dy = dx + (-vsx / vs - dx) * slide, dy + (-vsy / vs - dy) * slide
		local dirNorm = math.sqrt(dx * dx + dy * dy)
		if dirNorm > 1e-9 then
			dx, dy = dx / dirNorm, dy / dirNorm
		end
	end
	return force * dx, force * dy, u
end

-- Adds low-speed standstill damping and applies the mandatory total-force friction clamp (<= mu * Fz).
local function dampAndClamp(
	p: P,
	fx: number,
	fy: number,
	vx: number,
	vsx: number,
	vy: number,
	fz: number,
	mu: number
): (number, number)
	if (fz - fz) + (mu - mu) ~= 0 or fz <= 0 or mu <= 0 then
		return 0, 0
	end
	local lowW = 1 - smoothstep(p.lowSpeedFadeStart, p.lowSpeedFadeEnd, math.abs(vx))
	if lowW > 0 and p.lowSpeedDamping > 0 then
		local c = p.lowSpeedDamping * lowW
		fx, fy = fx - c * vsx, fy - c * vy
	end
	local limit, norm = mu * fz, math.sqrt(fx * fx + fy * fy)
	if norm > limit and norm > 1e-12 then
		local k = limit / norm
		fx, fy = fx * k, fy * k
	end
	return fx, fy
end

-- Coulomb friction torques (brake + rolling resistance) stop wheel spin at zero without reversal.
local function intOmega(i: number, w: number, t: number, tf: number, h: number): number
	if (h - h) + (w - w) + (t - t) ~= 0 or h <= 0 then
		return if isFinite(w) then w else 0
	end
	local safeI = math.max(i, 1e-4)
	local w1 = w + (t / safeI) * h
	local cap = (math.max(if isFinite(tf) then tf else 0, 0) / safeI) * h
	return if math.abs(w1) <= cap then 0 else w1 - math.sign(w1) * cap
end

-- Substepped wheel + carcass relaxation solver (enforces >= 4 substeps to avoid sign oscillations).
-- Returns step-averaged (fx, fy) in Newtons and peak saturation ratio.
local function stepWheel(
	p: P,
	s: S,
	vx: number,
	vy: number,
	fz: number,
	ms: number,
	cs: number,
	td: number,
	tb: number,
	dt: number,
	n: number?
): (number, number, number)
	sanitizeState(s)
	local finA = (dt - dt) + (vx - vx) + (vy - vy) + (fz - fz)
	local finB = (ms - ms) + (cs - cs) + (td - td) + (tb - tb)
	if finA + finB ~= 0 or dt <= 0 then
		return 0, 0, 0
	end

	local req = if n ~= nil and isFinite(n) then math.floor(n) else MIN_SUBSTEPS
	local steps = math.clamp(req, MIN_SUBSTEPS, MAX_SUBSTEPS)
	local h, safeB = dt / steps, math.max(tb, 0)
	if fz <= 0 then
		for _ = 1, steps do
			s.omega = intOmega(p.wheelInertia, s.omega, td, safeB, h)
		end
		s.defX, s.defY = 0, 0
		return 0, 0, 0
	end

	local re = math.max(p.radius * 0.5, p.radius - (fz / math.max(p.verticalStiffness, 1)) / 3)
	local mu0 = effectiveMu(p, fz, ms)
	local rollT = math.max(p.rollingResistance, 0) * math.max(cs, 0) * fz * re
	local sumFx, sumFy, maxSat = 0, 0, 0
	for _ = 1, steps do
		local vsx = vx - s.omega * re
		local sx, sy = stepDef(p, s, vx, vsx, vy, h)
		local fx, fy, u = brush(p, fz, ms, sx, sy, vsx, vy)
		fx, fy = dampAndClamp(p, fx, fy, vx, vsx, vy, fz, mu0)
		clampDef(p, s, fz, mu0)
		s.omega = intOmega(p.wheelInertia, s.omega, td - fx * re, safeB + rollT, h)
		sumFx, sumFy, maxSat = sumFx + fx, sumFy + fy, math.max(maxSat, u)
	end
	return sumFx / steps, sumFy / steps, maxSat
end

local function createState(w: number?): RelaxationState
	return { defX = 0, defY = 0, omega = if w ~= nil and isFinite(w) then w else 0 }
end

local function resetState(s: S, w: number?)
	s.defX, s.defY, s.omega = 0, 0, if w ~= nil and isFinite(w) then w else 0
end

local function newOutput(): WheelStepOutput
	return { fx = 0, fy = 0, maxSaturation = 0, effectiveSlipX = 0, effectiveSlipY = 0, omega = 0 }
end

local function stepWheelInto(p: P, s: S, i: WheelStepInput, dt: number, out: WheelStepOutput)
	local fx, fy, sat = stepWheel(
		p,
		s,
		i.vx,
		i.vy,
		i.fz,
		i.muScale,
		i.crrScale,
		i.driveTorque,
		i.brakeTorque,
		dt,
		i.substeps
	)
	local sigX, sigY = safeRelax(p.relaxX), safeRelax(p.relaxY)
	out.fx, out.fy, out.maxSaturation = fx, fy, sat
	out.effectiveSlipX, out.effectiveSlipY, out.omega = s.defX / sigX, s.defY / sigY, s.omega
end

return table.freeze({
	MIN_SUBSTEPS = MIN_SUBSTEPS,
	SEDAN_PARAMS = SEDAN_PARAMS,
	smoothstep = smoothstep,
	createState = createState,
	resetState = resetState,
	newOutput = newOutput,
	effectiveMu = effectiveMu,
	stepDeflection = stepDef,
	clampDeflection = clampDef,
	brushForce = brush,
	applyStandstillDampingAndClamp = dampAndClamp,
	integrateOmega = intOmega,
	stepWheel = stepWheel,
	stepWheelInto = stepWheelInto,
})
