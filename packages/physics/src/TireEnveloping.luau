--!strict
--!native
--!optimize 2

-- MF-Swift-inspired tandem elliptical cam and multi-sample tire enveloping filter.
-- Converts road height samples across the contact patch into smooth effective height zEff,
-- effective slope slopeEff, and curb-impact normal force decomposition (pure SI, zero alloc).
-- Sources: docs/research/04-tires/14-enveloping-and-rough-roads.md (Schmeitz & Pacejka 2004),
-- docs/research/04-tires/08-contact-deformation-damage.md.

export type EnvelopingConfig = {
	unloadedRadiusM: number,
	contactHalfLengthM: number,
	camSpacingRatio: number, -- fraction of full contact length 2a (~0.8)
	camLengthRatio: number, -- horizontal cam semi-axis a_e / R0 (~0.35)
	camHeightRatio: number, -- vertical cam semi-axis b_e / R0 (~0.65)
	maxSlopeAngleRad: number,
	spatialLagM: number, -- carcass belt relaxation length for stateful filter (m)
	maxSettlingTimeSec: number,
}

export type EnvelopingInput = {
	leadingHeightM: number, -- road height ahead of wheel center (m)
	centerHeightM: number, -- road height at wheel center (m)
	trailingHeightM: number, -- road height behind wheel center (m)
	normalLoadN: number, -- vertical load Fz (N, >= 0)
	sampleHalfSpanM: number?,
	contactHalfLengthM: number?,
	longitudinalSpeedMs: number?,
}

export type EnvelopingState = {
	initialized: boolean,
	zEff: number,
	slopeEff: number,
}

export type EnvelopingOutput = {
	zEff: number, -- smooth effective road height w(x) (m)
	slopeEff: number, -- effective slope tan(beta), positive = climbing ahead
	slopeAngleRad: number, -- effective road plane angle beta (rad)
	normalForward: number, -- effective unit normal forward component (-sin beta)
	normalUp: number, -- effective unit normal upward component (cos beta)
	frontCamHeightM: number,
	rearCamHeightM: number,
	longitudinalImpactForceN: number, -- curb-impact retarding force (-Fz * sin beta, N)
	verticalForceN: number, -- effective vertical support force (Fz * cos beta, N)
	peakHeightReductionM: number, -- max(0, maxSampleHeight - zEff) (m)
}

type C = EnvelopingConfig
type I = EnvelopingInput
type S = EnvelopingState
type O = EnvelopingOutput

local MIN_R, MIN_HALF, MIN_AXIS, MIN_SPAN = 0.1, 0.02, 0.015, 0.01
local MAX_SLOPE_RAD = math.rad(75)

local function fin(v: number, fb: number): number
	return if v - v == 0 then v else fb
end

local function cl(v: number, fb: number, lo: number, hi: number): number
	return math.clamp(if v - v == 0 then v else fb, lo, hi)
end

local SEDAN_PRESET: C = table.freeze({
	unloadedRadiusM = 0.344,
	contactHalfLengthM = 0.070,
	camSpacingRatio = 0.80,
	camLengthRatio = 0.35,
	camHeightRatio = 0.65,
	maxSlopeAngleRad = math.rad(55),
	spatialLagM = 0.120,
	maxSettlingTimeSec = 0.12,
})

local function buildPresets(): { [string]: C }
	local sp = table.clone(SEDAN_PRESET)
	sp.unloadedRadiusM, sp.contactHalfLengthM, sp.camHeightRatio, sp.spatialLagM =
		0.3275, 0.068, 0.60, 0.105
	local off = table.clone(SEDAN_PRESET)
	off.unloadedRadiusM, off.contactHalfLengthM = 0.4364, 0.105
	off.camLengthRatio, off.camHeightRatio, off.spatialLagM = 0.38, 0.70, 0.160
	local trk = table.clone(SEDAN_PRESET)
	trk.unloadedRadiusM, trk.contactHalfLengthM = 0.5218, 0.125
	trk.camLengthRatio, trk.camHeightRatio, trk.spatialLagM = 0.35, 0.70, 0.180
	return table.freeze({
		Sedan = SEDAN_PRESET,
		Sport = table.freeze(sp),
		OffRoad = table.freeze(off),
		HeavyTruck = table.freeze(trk),
	})
end

local function zeroOut(out: O)
	out.zEff, out.slopeEff, out.slopeAngleRad, out.normalForward, out.normalUp = 0, 0, 0, 0, 1
	out.frontCamHeightM, out.rearCamHeightM = 0, 0
	out.longitudinalImpactForceN, out.verticalForceN, out.peakHeightReductionM = 0, 0, 0
end

local function camH(xc: number, xs: number, zs: number, ae: number, be: number, cur: number)
	local dx = math.abs(xs - xc)
	if dx >= ae then
		return cur
	end
	local u = dx / ae
	local c = zs - be * (1 - math.sqrt(math.max(0, 1 - u * u)))
	return if c > cur then c else cur
end

local function interp3(xc: number, span: number, zT: number, zC: number, zL: number): number
	if span <= 1e-6 then
		return zC
	end
	if xc >= 0 then
		return zC + (zL - zC) * math.clamp(xc / span, 0, 1)
	end
	return zC + (zT - zC) * math.clamp(-xc / span, 0, 1)
end

local function camGeom(cfg: C, patchOv: number?): (number, number, number, number)
	local r0 = math.max(fin(cfg.unloadedRadiusM, 0.344), MIN_R)
	local pRaw = if patchOv ~= nil then patchOv else cfg.contactHalfLengthM
	local pHalf = math.max(fin(pRaw, 0.07), MIN_HALF)
	local ae = math.max(r0 * cl(cfg.camLengthRatio, 0.35, 0.15, 0.90), MIN_AXIS)
	local be = math.max(r0 * cl(cfg.camHeightRatio, 0.65, 0.15, 1.20), MIN_AXIS)
	local halfSp = math.max(pHalf * cl(cfg.camSpacingRatio, 0.80, 0.25, 1.25), MIN_SPAN)
	local maxAng = cl(cfg.maxSlopeAngleRad, math.rad(55), math.rad(5), MAX_SLOPE_RAD)
	return ae, be, halfSp, maxAng
end

local function writePlane(
	out: O,
	zE: number,
	slope: number,
	maxA: number,
	peakZ: number,
	fzR: number
)
	local ang = math.clamp(math.atan(slope), -maxA, maxA)
	local sB, cB, fz = math.sin(ang), math.cos(ang), math.max(fin(fzR, 0), 0)
	out.zEff, out.slopeEff, out.slopeAngleRad = zE, math.tan(ang), ang
	out.normalForward, out.normalUp = -sB, cB
	out.longitudinalImpactForceN, out.verticalForceN = -fz * sB, fz * cB
	out.peakHeightReductionM = math.max(0, peakZ - zE)
end

local function bracketZ(offs: { number }, hts: { number }, n: number, xt: number): number
	local lX, lZ, rX, rZ = -math.huge, 0, math.huge, 0
	for i = 1, n do
		local xi, zi = fin(offs[i], 0), fin(hts[i], 0)
		if xi <= xt and xi > lX then
			lX, lZ = xi, zi
		end
		if xi >= xt and xi < rX then
			rX, rZ = xi, zi
		end
	end
	if lX > -math.huge and rX < math.huge and rX > lX then
		return lZ + (rZ - lZ) * ((xt - lX) / (rX - lX))
	end
	return if lX > -math.huge then lZ else rZ
end

local function newOutput(): O
	local out = ({} :: any) :: O
	zeroOut(out)
	return out
end

local function createState(initialHeightM: number?): S
	local z0 = if initialHeightM ~= nil then fin(initialHeightM, 0) else 0
	return { initialized = initialHeightM ~= nil, zEff = z0, slopeEff = 0 }
end

local function resetState(state: S, initialHeightM: number?)
	state.initialized = initialHeightM ~= nil
	state.zEff = if initialHeightM ~= nil then fin(initialHeightM, 0) else 0
	state.slopeEff = 0
end

-- Stateless 3-sample tandem-cam enveloping solver (leading, center, trailing). Zero allocations.
local function solveInto(cfg: C, inp: I, out: O)
	local zC = fin(inp.centerHeightM, 0)
	local zL, zT = fin(inp.leadingHeightM, zC), fin(inp.trailingHeightM, zC)
	local ae, be, cfgHalf, maxAng = camGeom(cfg, inp.contactHalfLengthM)
	local rawSpan = if inp.sampleHalfSpanM ~= nil then inp.sampleHalfSpanM else cfgHalf
	local xSpan = math.max(fin(rawSpan, cfgHalf), MIN_SPAN)
	local halfSp = math.min(cfgHalf, xSpan)

	local zF = interp3(halfSp, xSpan, zT, zC, zL)
	zF = camH(halfSp, xSpan, zL, ae, be, zF)
	zF = camH(halfSp, 0, zC, ae, be, zF)
	zF = camH(halfSp, -xSpan, zT, ae, be, zF)

	local zR = interp3(-halfSp, xSpan, zT, zC, zL)
	zR = camH(-halfSp, -xSpan, zT, ae, be, zR)
	zR = camH(-halfSp, 0, zC, ae, be, zR)
	zR = camH(-halfSp, xSpan, zL, ae, be, zR)

	out.frontCamHeightM, out.rearCamHeightM = zF, zR
	local peakZ = math.max(zL, zC, zT)
	writePlane(out, 0.5 * (zF + zR), (zF - zR) / (2 * halfSp), maxAng, peakZ, inp.normalLoadN)
end

local function solve(cfg: C, inp: I): O
	local out = newOutput()
	solveInto(cfg, inp, out)
	return out
end

-- Stateless N-sample tandem-cam enveloping solver over arbitrary longitudinal offsets. Zero alloc.
local function solveMultiSampleInto(
	cfg: C,
	offsetsM: { number },
	heightsM: { number },
	sampleCount: number,
	normalLoadN: number,
	out: O,
	contactHalfLengthM: number?
)
	local n = math.min(math.floor(fin(sampleCount, 0)), #offsetsM, #heightsM)
	if n <= 0 then
		zeroOut(out)
		return
	end
	local ae, be, halfSp, maxAng = camGeom(cfg, contactHalfLengthM)
	if n == 1 then
		local z0 = fin(heightsM[1], 0)
		out.frontCamHeightM, out.rearCamHeightM = z0, z0
		writePlane(out, z0, 0, maxAng, z0, normalLoadN)
		return
	end

	local minX, maxX, peakZ = math.huge, -math.huge, -math.huge
	for i = 1, n do
		local xi, zi = fin(offsetsM[i], 0), fin(heightsM[i], 0)
		minX, maxX, peakZ = math.min(minX, xi), math.max(maxX, xi), math.max(peakZ, zi)
	end
	local availHalf = 0.5 * (maxX - minX)
	if availHalf < MIN_SPAN then
		out.frontCamHeightM, out.rearCamHeightM = peakZ, peakZ
		writePlane(out, peakZ, 0, maxAng, peakZ, normalLoadN)
		return
	end

	local cX, effH = 0.5 * (minX + maxX), math.min(halfSp, availHalf)
	local xF, xR = cX + effH, cX - effH
	local zF, zR = bracketZ(offsetsM, heightsM, n, xF), bracketZ(offsetsM, heightsM, n, xR)
	for i = 1, n do
		local xi, zi = fin(offsetsM[i], 0), fin(heightsM[i], 0)
		zF = camH(xF, xi, zi, ae, be, zF)
		zR = camH(xR, xi, zi, ae, be, zR)
	end
	out.frontCamHeightM, out.rearCamHeightM = zF, zR
	writePlane(out, 0.5 * (zF + zR), (zF - zR) / (2 * effH), maxAng, peakZ, normalLoadN)
end

-- Stateful tandem-cam + frame-rate-invariant spatial carcass belt filter. Zero allocations.
local function stepInto(cfg: C, state: S, inp: I, dt: number, out: O)
	solveInto(cfg, inp, out)
	local sZ, sSlope = fin(state.zEff, out.zEff), fin(state.slopeEff, out.slopeEff)
	if not state.initialized then
		state.initialized, state.zEff, state.slopeEff = true, out.zEff, out.slopeEff
		return
	end
	local _, _, _, maxAng = camGeom(cfg, inp.contactHalfLengthM)
	local peakZ =
		math.max(fin(inp.leadingHeightM, 0), fin(inp.centerHeightM, 0), fin(inp.trailingHeightM, 0))
	local safeDt = fin(dt, 0)
	if safeDt <= 0 then
		writePlane(out, sZ, sSlope, maxAng, peakZ, inp.normalLoadN)
		return
	end
	local vx = math.abs(fin(inp.longitudinalSpeedMs or 0, 0))
	local lagM = math.max(fin(cfg.spatialLagM, 0.12), 0.005)
	local maxTau = math.max(fin(cfg.maxSettlingTimeSec, 0.12), 0.005)
	local a = 1 - math.exp(-math.min((vx * safeDt) / lagM + safeDt / maxTau, 50))
	local nextZ, nextSlope = sZ + (out.zEff - sZ) * a, sSlope + (out.slopeEff - sSlope) * a
	state.zEff, state.slopeEff = nextZ, nextSlope
	writePlane(out, nextZ, nextSlope, maxAng, peakZ, inp.normalLoadN)
end

return table.freeze({
	PRESETS = buildPresets(),
	newOutput = newOutput,
	createState = createState,
	resetState = resetState,
	solveInto = solveInto,
	solve = solve,
	solveMultiSampleInto = solveMultiSampleInto,
	stepInto = stepInto,
})
