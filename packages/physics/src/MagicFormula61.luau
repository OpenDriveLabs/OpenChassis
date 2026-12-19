--!strict
--!native
--!optimize 2

-- Magic Formula 5.2 / 6.1 / 6.2 steady-state tire model (Pacejka & Besselink 2012,
-- eq. 4.E1-4.E78; Besselink, Schmeitz & Pacejka 2010, VSD 48 suppl. 1, A54-A60).
-- Port of docs/research/validation/mf61.js (MIT structure from MFeval.jl).
-- Outputs follow the ISO-W .tir convention (flip Fy/Mz for wheel-left-positive frames).

export type TireCoefficients = { [string]: number }

export type TireInput = {
	fz: number,
	kappa: number,
	alpha: number,
	gamma: number,
	vx: number?,
	pressurePa: number?,
	useAlphaStar: boolean?,
}

export type TireOutput = {
	fx0: number,
	fy0: number,
	mz0: number,
	fx: number,
	fy: number,
	mz: number,
	mux: number,
	muy: number,
	kxk: number,
	kya: number,
	t: number,
	mzr: number,
	gxa: number,
	gyk: number,
	dpi: number,
}

type C = TireCoefficients

local SCALING_KEYS =
	"LFZO LCX LMUX LEX LKX LHX LVX LCY LMUY LEY LKY LKYC LKZC LHY LVY LTR LRES LXAL LYKA LVYKA LS LMX LVMX LMY LMP"
local COEFF_KEYS = [[
FNOMIN UNLOADED_RADIUS NOMPRES INFLPRES LONGVL VXLOW FZMIN FZMAX KPUMIN KPUMAX ALPMIN ALPMAX CAMMIN CAMMAX FITTYP VERTICAL_STIFFNESS VERTICAL_DAMPING PFZ1 PTX1 PTX2 PTX3 PTY1 PTY2
PCX1 PDX1 PDX2 PDX3 PEX1 PEX2 PEX3 PEX4 PKX1 PKX2 PKX3 PHX1 PHX2 PVX1 PVX2 PPX1 PPX2 PPX3 PPX4
PCY1 PDY1 PDY2 PDY3 PEY1 PEY2 PEY3 PEY4 PEY5 PKY1 PKY2 PKY3 PKY4 PKY5 PKY6 PKY7 PHY1 PHY2 PHY3 PVY1 PVY2 PVY3 PVY4 PPY1 PPY2 PPY3 PPY4 PPY5
RBX1 RBX2 RBX3 RCX1 REX1 REX2 RHX1 RBY1 RBY2 RBY3 RBY4 RCY1 REY1 REY2 RHY1 RHY2 RVY1 RVY2 RVY3 RVY4 RVY5 RVY6
QBZ1 QBZ2 QBZ3 QBZ4 QBZ5 QBZ9 QBZ10 QCZ1 QDZ1 QDZ2 QDZ3 QDZ4 QDZ6 QDZ7 QDZ8 QDZ9 QDZ10 QDZ11 QEZ1 QEZ2 QEZ3 QEZ4 QEZ5 QHZ1 QHZ2 QHZ3 QHZ4 PPZ1 PPZ2 SSZ1 SSZ2 SSZ3 SSZ4
]]

-- Project Chrono Sedan_Pac02Tire.tir (BSD-3, 245/40 R18, LFZO = 0.81) + MF 6.1 pressure study
-- coefficients from docs/research/04-tires/19-mf61-pressure-study-and-validation.md (p0 = 220 kPa).
local SEDAN_PAC02_TIR = [[
FITTYP=21 LONGVL=16.7 FNOMIN=4850 UNLOADED_RADIUS=0.344 VERTICAL_STIFFNESS=280835 VERTICAL_DAMPING=2000 NOMPRES=220000 INFLPRES=220000 LFZO=0.81 PFZ1=0.70
PCX1=1.6411 PDX1=1.1739 PDX2=-0.16395 PEX1=0.46403 PEX2=0.25022 PEX3=0.067842 PEX4=-3.7604e-5 PKX1=22.303 PKX2=0.48896 PKX3=0.21253
PHX1=0.0012297 PHX2=0.0004318 PVX1=-8.8098e-6 PVX2=1.862e-5 PPX1=-0.35 PPX2=0.38 PPX3=-0.09 PPX4=-0.06
PCY1=1.3507 PDY1=1.0489 PDY2=-0.18033 PDY3=-2.8821 PEY1=-0.0074722 PEY2=-0.0063208 PEY3=-9.9935 PEY4=-760.14
PKY1=-21.92 PKY2=2.0012 PKY3=-0.024778 PKY4=2 PHY1=0.0026747 PHY2=8.9094e-5 PHY3=0.031415 PVY1=0.037318 PVY2=-0.010049 PVY3=-0.32931 PVY4=-0.69553
PPY1=-0.62 PPY2=-0.06 PPY3=-0.08 PPY4=-0.10 PTX1=2.3657 PTX2=1.4112 PTX3=0.56626 PTY1=2.1439 PTY2=1.9829
]]

local MagicFormula61 = {}

local function isFinite(x: number): boolean
	return x - x == 0
end

local function sgn1(x: number): number
	return if x >= 0 then 1 else -1
end

local function clampOpt(x: number, lo: number, hi: number): number
	return math.clamp(x, if lo ~= 0 then lo else -math.huge, if hi ~= 0 then hi else math.huge)
end

local function mfCurve(b: number, c: number, d: number, e: number, x: number): number
	local bx = b * x
	return d * math.sin(c * math.atan(bx - e * (bx - math.atan(bx))))
end

local function mfWeight(b: number, c: number, e: number, x: number): number
	local bx = b * x
	return math.cos(c * math.atan(bx - e * (bx - math.atan(bx))))
end

local function mfWeightNorm(b: number, cw: number, e: number, x: number, sh: number): number
	local g0 = mfWeight(b, cw, e, sh)
	return if math.abs(g0) > 1e-9 then mfWeight(b, cw, e, x + sh) / g0 else 1
end

local function fy0G0(c: C, a: number, fz: number, dfz: number, dpi: number, flip: number): number
	local fz0p = c.LFZO * c.FNOMIN
	local kyDen = c.PKY2 * (1 + c.PPY2 * dpi)
	local kyArg = if math.abs(kyDen) > 1e-9 then (fz / fz0p) / kyDen else 0
	local kya = c.PKY1 * fz0p * (1 + c.PPY1 * dpi) * math.sin(c.PKY4 * math.atan(kyArg)) * c.LKY
	local ay, cy = a + (c.PHY1 + c.PHY2 * dfz) * c.LHY, c.PCY1 * c.LCY
	local svy = fz * (c.PVY1 + c.PVY2 * dfz) * c.LVY * c.LMUY
	local dy = (c.PDY1 + c.PDY2 * dfz) * (1 + c.PPY3 * dpi + c.PPY4 * dpi * dpi) * c.LMUY * fz
	local ey = math.min((c.PEY1 + c.PEY2 * dfz) * (1 - c.PEY3 * sgn1(ay)) * c.LEY, 1)
	local by = kya / (cy * dy + 1e-6 * sgn1(dy))
	return (mfCurve(by, cy, dy, ey, ay) + svy) * flip
end

local function zeroOutput(out: TireOutput)
	out.fx0, out.fy0, out.mz0, out.fx, out.fy, out.mz = 0, 0, 0, 0, 0, 0
	out.mux, out.muy, out.kxk, out.kya, out.t, out.mzr = 0, 0, 0, 0, 0, 0
	out.gxa, out.gyk, out.dpi = 1, 1, 0
end

function MagicFormula61.parseTir(text: string): TireCoefficients
	local parsed: TireCoefficients = {}
	for raw in string.gmatch(text, "[^\r\n]+") do
		local line = string.gsub(raw, "%$.*$", "")
		for k, v in string.gmatch(line, "([A-Za-z_][A-Za-z0-9_]*)%s*=%s*([^%s]+)") do
			local num = tonumber(v)
			if num ~= nil and isFinite(num) then
				parsed[string.upper(k)] = num
			end
		end
	end
	return parsed
end

function MagicFormula61.prepare(raw: { [string]: number }): TireCoefficients
	local c: TireCoefficients = {}
	for k in string.gmatch(COEFF_KEYS, "%S+") do
		local v = raw[k]
		c[k] = if type(v) == "number" and isFinite(v) then v else 0
	end
	for k in string.gmatch(SCALING_KEYS, "%S+") do
		local v = raw[k]
		c[k] = if type(v) == "number" and isFinite(v) then v else 1
	end
	c.PKY4 = if c.PKY4 ~= 0 then c.PKY4 else 2
	c.INFLPRES = if c.INFLPRES ~= 0 then c.INFLPRES else c.NOMPRES
	if c.NOMPRES == 0 then
		c.NOMPRES, c.INFLPRES = 1, 1
	end
	c.FZMAX = if c.FZMAX ~= 0 then c.FZMAX else math.huge
	return table.freeze(c)
end

function MagicFormula61.newOutput(): TireOutput
	local out = ({} :: any) :: TireOutput
	zeroOutput(out)
	return out
end

function MagicFormula61.verticalStiffness(c: C, pressurePa: number?): number
	local nomP, press = c.NOMPRES, if pressurePa ~= nil then pressurePa else c.INFLPRES
	if not isFinite(press) or press <= 0 or not isFinite(nomP) or nomP <= 0 then
		return math.max(0, c.VERTICAL_STIFFNESS)
	end
	return math.max(0, c.VERTICAL_STIFFNESS * (1 + c.PFZ1 * ((press - nomP) / nomP)))
end

function MagicFormula61.relaxationLengths(c: C, fz: number, gamma: number?): (number, number)
	local g, fz0p = if gamma ~= nil then gamma else 0, c.LFZO * c.FNOMIN
	if (fz - fz) + (g - g) + (fz0p - fz0p) ~= 0 or fz <= 0 or fz0p <= 0 then
		return 0, 0
	end
	local dfz, r0 = (fz - fz0p) / fz0p, c.UNLOADED_RADIUS
	local sigX = fz * (c.PTX1 + c.PTX2 * dfz) * math.exp(-c.PTX3 * dfz) * r0 / fz0p
	local den, kG = c.PTY2 * fz0p, 1 - c.PKY3 * math.abs(g)
	local sigY = if math.abs(den) > 1e-9
		then c.PTY1 * math.sin(2 * math.atan(fz / den)) * kG * r0 * c.LFZO
		else 0
	return math.max(0, sigX), math.max(0, sigY)
end

function MagicFormula61.solveInto(c: C, input: TireInput, out: TireOutput)
	local rawFz, rawK, rawA, rawG = input.fz, input.kappa, input.alpha, input.gamma
	local vcx = if input.vx ~= nil then input.vx else c.LONGVL
	local press = if input.pressurePa ~= nil then input.pressurePa else c.INFLPRES
	local fz0p = c.LFZO * c.FNOMIN
	local finA = (rawFz - rawFz) + (rawK - rawK) + (rawA - rawA) + (rawG - rawG)
	local finB = (vcx - vcx) + (press - press) + (fz0p - fz0p)
	if finA + finB ~= 0 or rawFz <= 0 or press <= 0 or fz0p <= 0 then
		zeroOutput(out)
		return
	end

	local useAStar = if input.useAlphaStar ~= nil then input.useAlphaStar else true
	local fz = math.min(rawFz, c.FZMAX)
	local kappa = clampOpt(rawK, c.KPUMIN, c.KPUMAX)
	local alpha = clampOpt(rawA, c.ALPMIN, c.ALPMAX)
	local gamma = clampOpt(rawG, c.CAMMIN, c.CAMMAX)
	local dpi, dfz = (press - c.NOMPRES) / c.NOMPRES, (fz - fz0p) / fz0p
	local dpi2, dfz2 = dpi * dpi, dfz * dfz
	local isMF52 = c.FITTYP == 6 or c.FITTYP == 21
	local tanA, sgnV = math.tan(alpha), sgn1(vcx)
	local aStar = if useAStar then tanA * sgnV else alpha
	local gStar = if useAStar then math.sin(gamma) else gamma
	local fyFlip = if useAStar and vcx < 0 then -1 else 1
	local vsy = tanA * math.abs(vcx)
	local vc = math.sqrt(vcx * vcx + vsy * vsy)
	local cosAp = math.cos(math.acos(math.clamp(vcx / (vc + 1e-6 * sgn1(vc)), -1, 1)))
	local lmux, lmuy = c.LMUX, c.LMUY
	local lmuySafe = if math.abs(lmuy) > 1e-9 then lmuy else 1e-9

	-- Pure longitudinal Fx0 (4.E9-4.E18)
	local cx = c.PCX1 * c.LCX
	local pMux = (1 + c.PPX3 * dpi + c.PPX4 * dpi2) * (1 - c.PDX3 * gamma * gamma)
	local mux = (c.PDX1 + c.PDX2 * dfz) * pMux * lmux
	local dx = mux * fz
	local pKx = math.exp(c.PKX3 * dfz) * (1 + c.PPX1 * dpi + c.PPX2 * dpi2)
	local kxk = fz * (c.PKX1 + c.PKX2 * dfz) * pKx * c.LKX
	local bx = kxk / (cx * dx + 1e-6 * sgn1(dx))
	local kx = kappa + (c.PHX1 + c.PHX2 * dfz) * c.LHX
	local svx = fz * (c.PVX1 + c.PVX2 * dfz) * c.LVX * lmux
	local exBase = (c.PEX1 + c.PEX2 * dfz + c.PEX3 * dfz2) * (1 - c.PEX4 * sgn1(kx))
	local ex = math.min(exBase * c.LEX, 1)
	local fx0 = (mfCurve(bx, cx, dx, ex, kx) + svx) * sgnV

	-- Pure lateral Fy0 (4.E19-4.E30)
	local g2 = gStar * gStar
	local kyDen = (c.PKY2 + c.PKY5 * g2) * (1 + c.PPY2 * dpi)
	local kyArg = if math.abs(kyDen) > 1e-9 then (fz / fz0p) / kyDen else 0
	local kyS = math.sin(c.PKY4 * math.atan(kyArg)) * (1 - c.PKY3 * math.abs(gStar))
	local kya = c.PKY1 * fz0p * (1 + c.PPY1 * dpi) * kyS * c.LKY
	local svyg = fz * (c.PVY3 + c.PVY4 * dfz) * gStar * c.LKYC * lmuy
	local shyBase, kyap = (c.PHY1 + c.PHY2 * dfz) * c.LHY, kya + 1e-6 * sgn1(kya)
	local kyg0 = fz * (c.PKY6 + c.PKY7 * dfz) * (1 + c.PPY5 * dpi) * c.LKYC
	local shy = shyBase + if isMF52 then c.PHY3 * gStar * c.LKYC else (kyg0 * gStar - svyg) / kyap
	local svy = fz * (c.PVY1 + c.PVY2 * dfz) * c.LVY * lmuy + svyg
	local ay, cy = aStar + shy, c.PCY1 * c.LCY
	local pMuy = (1 + c.PPY3 * dpi + c.PPY4 * dpi2) * (1 - c.PDY3 * g2)
	local muy = (c.PDY1 + c.PDY2 * dfz) * pMuy * lmuy
	local dy = muy * fz
	local eyG = 1 + c.PEY5 * g2 - (c.PEY3 + c.PEY4 * gStar) * sgn1(ay)
	local ey = math.min((c.PEY1 + c.PEY2 * dfz) * eyG * c.LEY, 1)
	local by = kya / (cy * dy + 1e-6 * sgn1(dy))
	local fy0 = (mfCurve(by, cy, dy, ey, ay) + svy) * fyFlip

	-- Combined Fx (Gxa, 4.E50-4.E57) & Fy (Gyk, 4.E58-4.E67)
	local gxa = 1
	if c.RCX1 ~= 0 then
		local bxa = (c.RBX1 + c.RBX3 * g2) * math.cos(math.atan(c.RBX2 * kappa)) * c.LXAL
		gxa = mfWeightNorm(bxa, c.RCX1, math.min(c.REX1 + c.REX2 * dfz, 1), aStar, c.RHX1)
	end
	local fx = gxa * fx0
	local rvG = (c.RVY1 + c.RVY2 * dfz + c.RVY3 * gStar) * math.cos(math.atan(c.RVY4 * aStar))
	local svyk = muy * fz * rvG * math.sin(c.RVY5 * math.atan(c.RVY6 * kappa)) * c.LVYKA
	local gyk = 1
	if c.RCY1 ~= 0 then
		local byk = (c.RBY1 + c.RBY4 * g2) * math.cos(math.atan(c.RBY2 * (aStar - c.RBY3))) * c.LYKA
		gyk = mfWeightNorm(
			byk,
			c.RCY1,
			math.min(c.REY1 + c.REY2 * dfz, 1),
			kappa,
			c.RHY1 + c.RHY2 * dfz
		)
	end
	local fy = gyk * fy0 + svyk

	-- Self-aligning torque Mz0 & combined Mz (4.E31-4.E47, 4.E71-4.E78, A54-A56)
	local fzM, r0 = math.max(fz, c.FZMIN), c.UNLOADED_RADIUS
	local ar = aStar + shy + svy / kyap
	local at = aStar + c.QHZ1 + c.QHZ2 * dfz + (c.QHZ3 + c.QHZ4 * dfz) * gStar
	local btG = (1 + c.QBZ4 * gamma + c.QBZ5 * math.abs(gamma)) * c.LKY / lmuySafe
	local bt, ct = (c.QBZ1 + c.QBZ2 * dfz + c.QBZ3 * dfz2) * btG, c.QCZ1
	local dtG = (1 - c.PPZ1 * dpi) * (1 + c.QDZ3 * gamma + c.QDZ4 * gamma * gamma) * c.LTR
	local dt = (c.QDZ1 + c.QDZ2 * dfz) * dtG * fzM * (r0 / fz0p)
	local etG = 1 + (c.QEZ4 + c.QEZ5 * gStar) * (2 / math.pi) * math.atan(bt * ct * at)
	local et = math.min((c.QEZ1 + c.QEZ2 * dfz + c.QEZ3 * dfz2) * etG, 1)
	local t0 = dt * mfWeight(bt, ct, et, at) * cosAp
	local g0MFy0 = fy0G0(c, aStar, fzM, dfz, dpi, fyFlip)
	local br = c.QBZ9 * c.LKY / lmuySafe + c.QBZ10 * by * cy
	local drP = (c.QDZ8 + c.QDZ9 * dfz) * (1 + c.PPZ2 * dpi)
	local drG = (drP + (c.QDZ10 + c.QDZ11 * dfz) * math.abs(gStar)) * gStar * c.LKZC
	local dr = fzM * r0 * ((c.QDZ6 + c.QDZ7 * dfz) * c.LRES + drG) * lmuy * sgnV * math.cos(aStar)
	local mz0 = -t0 * g0MFy0 + dr * math.cos(math.atan(br * ar)) * cosAp
	local r2 = ((kxk / kyap) * kappa) ^ 2
	local tanAr, tanAt = math.tan(ar), math.tan(at)
	local arEq = math.atan(math.sqrt(tanAr * tanAr + r2)) * sgn1(ar)
	local atEq = math.atan(math.sqrt(tanAt * tanAt + r2)) * sgn1(at)
	local s = r0 * (c.SSZ1 + c.SSZ2 * (fy / c.FNOMIN) + (c.SSZ3 + c.SSZ4 * dfz) * gamma) * c.LS
	local mzr = dr * math.cos(math.atan(br * arEq))
	local g0Fy0 = if fzM == fz then g0MFy0 else fy0G0(c, aStar, fz, dfz, dpi, fyFlip)
	local t = dt * mfWeight(bt, ct, et, atEq) * cosAp * c.LFZO
	local mz = if isMF52 then -t * (fy - svyk) + mzr + s * fx else -t * (gyk * g0Fy0) + mzr + s * fx

	out.fx0, out.fy0, out.mz0, out.fx, out.fy, out.mz = fx0, fy0, mz0, fx, fy, mz
	out.mux, out.muy, out.kxk, out.kya, out.t, out.mzr = mux, muy, kxk, kya, t, mzr
	out.gxa, out.gyk, out.dpi = gxa, gyk, dpi
end

function MagicFormula61.solve(c: C, input: TireInput): TireOutput
	local out = MagicFormula61.newOutput()
	MagicFormula61.solveInto(c, input, out)
	return out
end

MagicFormula61.SEDAN_PAC02 = MagicFormula61.prepare(MagicFormula61.parseTir(SEDAN_PAC02_TIR))

return table.freeze(MagicFormula61)
