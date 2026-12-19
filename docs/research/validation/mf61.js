// mf61.js — Magic Formula 5.2 / 6.1 / 6.2 (steady-state, no turn slip), pure JavaScript, zero dependencies.
// Equations: Pacejka & Besselink (2012), "Tire and Vehicle Dynamics", 3rd ed., eq. 4.E1–4.E78, and Besselink, Schmeitz & Pacejka (2010), VSD 48 suppl. 1 (A54–A60).
// Structure and implementation variants: MFeval.jl (port of Marco Furlan's MFeval), which claims equivalence with MFeval/TNO.
// ISO-W convention of the .tir file (same as MFeval/ADAMS): to use in this base's convention, flip the sign of Fy/Mz per 04-tires/03 §3.4.3.
// Validation (2026-12-18): 1,980 points from data/mf61_reference.csv (github.com/samvedh4502/mf61-tyre-model, MIT): Fx0 and Fx identical (0 N);
// Fy0 with useAlphaStar=false: ≤ 0.64 N (0.004 N with γ = 0); Mz0 with γ = 0: ≤ 0.24 N·m. See validation/validate-mf61.js and 04-tires/19.
// Usage: const c = mfPrepare(parseTir(tirText)); const r = mf61(c, { Fz: 4000, kappa: 0.05, alpha: 0.02, gamma: 0, Vx: 16.7 });
/*
MIT License — parts of this file follow the structure of MFeval.jl
Copyright (c) 2026 MFeval.jl contributors (https://github.com/matheusft/MFeval_julia)
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
*/


var MF_SCALING = ["LFZO","LCX","LMUX","LEX","LKX","LHX","LVX","LCY","LMUY","LEY","LKY","LKYC","LKZC","LHY","LVY","LTR","LRES","LXAL","LYKA","LVYKA","LS","LMX","LVMX","LMY","LMP"];

function parseTir(text) {
  const P = {};
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/\$.*$/, "").trim();
    const m = line.match(/^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$/);
    if (!m) continue;
    const v = m[2].trim();
    const num = Number(v);
    P[m[1].toUpperCase()] = Number.isFinite(num) ? num : v.replace(/^'|'$/g, "");
  }
  return P;
}

function mfParam(P, k) { const v = P[k]; if (typeof v === "number") return v; return MF_SCALING.includes(k) ? 1 : 0; }

function mfPrepare(P) { // returns an object with all numeric coefficients (missing: λ = 1, others = 0)
  const keys = ["FNOMIN","UNLOADED_RADIUS","NOMPRES","INFLPRES","LONGVL","VXLOW","FZMIN","FZMAX","KPUMIN","KPUMAX","ALPMIN","ALPMAX","CAMMIN","CAMMAX","FITTYP",
    "PCX1","PDX1","PDX2","PDX3","PEX1","PEX2","PEX3","PEX4","PKX1","PKX2","PKX3","PHX1","PHX2","PVX1","PVX2","PPX1","PPX2","PPX3","PPX4",
    "PCY1","PDY1","PDY2","PDY3","PEY1","PEY2","PEY3","PEY4","PEY5","PKY1","PKY2","PKY3","PKY4","PKY5","PKY6","PKY7","PHY1","PHY2","PHY3","PVY1","PVY2","PVY3","PVY4","PPY1","PPY2","PPY3","PPY4","PPY5",
    "RBX1","RBX2","RBX3","RCX1","REX1","REX2","RHX1","RBY1","RBY2","RBY3","RBY4","RCY1","REY1","REY2","RHY1","RHY2","RVY1","RVY2","RVY3","RVY4","RVY5","RVY6",
    "QBZ1","QBZ2","QBZ3","QBZ4","QBZ5","QBZ9","QBZ10","QCZ1","QDZ1","QDZ2","QDZ3","QDZ4","QDZ6","QDZ7","QDZ8","QDZ9","QDZ10","QDZ11","QEZ1","QEZ2","QEZ3","QEZ4","QEZ5","QHZ1","QHZ2","QHZ3","QHZ4","PPZ1","PPZ2","SSZ1","SSZ2","SSZ3","SSZ4",
    ...MF_SCALING];
  const C = {}; for (const k of keys) C[k] = mfParam(P, k);
  if (!C.PKY4) C.PKY4 = 2; // MF 5.2 does not have PKY4; the sin(2·atan(...)) form is equivalent to PKY4 = 2
  if (!C.INFLPRES) C.INFLPRES = C.NOMPRES; if (!C.NOMPRES) { C.NOMPRES = 1; C.INFLPRES = 1; }
  if (!C.FZMAX) C.FZMAX = Infinity;
  return C;
}

function sgn1(x) { return x >= 0 ? 1 : -1; }

function mfCurve(B, C, D, E, x) { return D * Math.sin(C * Math.atan(B * x - E * (B * x - Math.atan(B * x)))); }

function mfFy0Gamma0(c, alphaStar, Fz, dfz, dpi, Vcx, useAlphaStar) {
  const Fz0p = c.LFZO * c.FNOMIN;
  const Kya = c.PKY1 * Fz0p * (1 + c.PPY1 * dpi) * Math.sin(c.PKY4 * Math.atan((Fz / Fz0p) / (c.PKY2 * (1 + c.PPY2 * dpi)))) * c.LKY;
  const SHy = (c.PHY1 + c.PHY2 * dfz) * c.LHY;
  const SVy = Fz * (c.PVY1 + c.PVY2 * dfz) * c.LVY * c.LMUY;
  const ay = alphaStar + SHy, Cy = c.PCY1 * c.LCY;
  const muy = Fz === 0 ? 0 : (c.PDY1 + c.PDY2 * dfz) * (1 + c.PPY3 * dpi + c.PPY4 * dpi * dpi) * c.LMUY;
  const Dy = muy * Fz;
  const Ey = Math.min((c.PEY1 + c.PEY2 * dfz) * (1 - c.PEY3 * sgn1(ay)) * c.LEY, 1);
  const By = Kya / (Cy * Dy + 1e-6 * sgn1(Dy));
  let Fy0 = mfCurve(By, Cy, Dy, Ey, ay) + SVy;
  if (useAlphaStar && Vcx < 0) Fy0 = -Fy0;
  return { Fy0, muy };
}

function mf61(c, inp) {
  const useAlphaStar = inp.useAlphaStar !== false;
  const Vcx = inp.Vx ?? c.LONGVL;
  const Fz = Math.min(Math.max(inp.Fz, 0), c.FZMAX);
  const kappa = Math.min(Math.max(inp.kappa ?? 0, c.KPUMIN || -Infinity), c.KPUMAX || Infinity);
  const alpha = Math.min(Math.max(inp.alpha ?? 0, c.ALPMIN || -Infinity), c.ALPMAX || Infinity);
  const gamma = Math.min(Math.max(inp.gamma ?? 0, c.CAMMIN || -Infinity), c.CAMMAX || Infinity);
  const press = inp.p || c.INFLPRES;
  const dpi = (press - c.NOMPRES) / c.NOMPRES;
  const Fz0p = c.LFZO * c.FNOMIN, dfz = (Fz - Fz0p) / Fz0p;
  const isMF52 = c.FITTYP === 6 || c.FITTYP === 21;
  const alphaStar = useAlphaStar ? Math.tan(alpha) * sgn1(Vcx) : alpha;
  const gammaStar = useAlphaStar ? Math.sin(gamma) : gamma;
  const Vsy = Math.tan(alpha) * Math.abs(Vcx);
  const Vc = Math.hypot(Vcx, Vsy);
  const alphaPrime = Math.acos(Math.min(Math.max(Vcx / (Vc + 1e-6 * sgn1(Vc)), -1), 1));
  const LMUX = c.LMUX, LMUY = c.LMUY; // LMUV = 0 and Amu = 1 → λ* = λ' = λ
  // ---- Fx0 (4.E9–4.E18)
  const Cx = c.PCX1 * c.LCX;
  const mux = Fz === 0 ? 0 : (c.PDX1 + c.PDX2 * dfz) * (1 + c.PPX3 * dpi + c.PPX4 * dpi * dpi) * (1 - c.PDX3 * gamma * gamma) * LMUX;
  const Dx = mux * Fz;
  const Kxk = Fz * (c.PKX1 + c.PKX2 * dfz) * Math.exp(c.PKX3 * dfz) * (1 + c.PPX1 * dpi + c.PPX2 * dpi * dpi) * c.LKX;
  const Bx = Kxk / (Cx * Dx + 1e-6 * sgn1(Dx));
  const SHx = (c.PHX1 + c.PHX2 * dfz) * c.LHX;
  const SVx = Fz * (c.PVX1 + c.PVX2 * dfz) * c.LVX * LMUX;
  const kx = kappa + SHx;
  const Ex = Math.min((c.PEX1 + c.PEX2 * dfz + c.PEX3 * dfz * dfz) * (1 - c.PEX4 * sgn1(kx)) * c.LEX, 1);
  let Fx0 = mfCurve(Bx, Cx, Dx, Ex, kx) + SVx;
  if (Vcx < 0) Fx0 = -Fx0;
  // ---- Fy0 (4.E19–4.E30)
  const Kya = c.PKY1 * Fz0p * (1 + c.PPY1 * dpi) * (1 - c.PKY3 * Math.abs(gammaStar)) *
    Math.sin(c.PKY4 * Math.atan((Fz / Fz0p) / ((c.PKY2 + c.PKY5 * gammaStar * gammaStar) * (1 + c.PPY2 * dpi)))) * c.LKY;
  const SVyg = Fz * (c.PVY3 + c.PVY4 * dfz) * gammaStar * c.LKYC * LMUY;
  let Kyg0, SHy;
  if (isMF52) {
    const Kya0 = c.PKY1 * Fz0p * Math.sin(c.PKY4 * Math.atan(Fz / (c.PKY2 * Fz0p))) * c.LKYC;
    Kyg0 = c.PHY3 * Kya0 + Fz * (c.PVY3 + c.PVY4 * dfz) * c.LKYC;
    SHy = (c.PHY1 + c.PHY2 * dfz) * c.LHY + c.PHY3 * gammaStar * c.LKYC;
  } else {
    Kyg0 = Fz * (c.PKY6 + c.PKY7 * dfz) * (1 + c.PPY5 * dpi) * c.LKYC;
    SHy = (c.PHY1 + c.PHY2 * dfz) * c.LHY + (Kyg0 * gammaStar - SVyg) / (Kya + 1e-6 * sgn1(Kya));
  }
  const SVy = Fz * (c.PVY1 + c.PVY2 * dfz) * c.LVY * LMUY + SVyg;
  const ay = alphaStar + SHy, Cy = c.PCY1 * c.LCY;
  const muy = Fz === 0 ? 0 : (c.PDY1 + c.PDY2 * dfz) * (1 + c.PPY3 * dpi + c.PPY4 * dpi * dpi) * (1 - c.PDY3 * gammaStar * gammaStar) * LMUY;
  const Dy = muy * Fz;
  const Ey = Math.min((c.PEY1 + c.PEY2 * dfz) * (1 + c.PEY5 * gammaStar * gammaStar - (c.PEY3 + c.PEY4 * gammaStar) * sgn1(ay)) * c.LEY, 1);
  const By = Kya / (Cy * Dy + 1e-6 * sgn1(Dy));
  let Fy0 = mfCurve(By, Cy, Dy, Ey, ay) + SVy;
  if (useAlphaStar && Vcx < 0) Fy0 = -Fy0;
  // ---- Combined Fx (4.E50–4.E57)
  const Cxa = c.RCX1, Exa = Math.min(c.REX1 + c.REX2 * dfz, 1), SHxa = c.RHX1;
  const Bxa = (c.RBX1 + c.RBX3 * gammaStar * gammaStar) * Math.cos(Math.atan(c.RBX2 * kappa)) * c.LXAL;
  const g = (B, C, E, x) => Math.cos(C * Math.atan(B * x - E * (B * x - Math.atan(B * x))));
  const Gxa = c.RCX1 ? g(Bxa, Cxa, Exa, alphaStar + SHxa) / g(Bxa, Cxa, Exa, SHxa) : 1;
  const Fx = Gxa * Fx0;
  // ---- Combined Fy (4.E58–4.E67)
  const DVyk = muy * Fz * (c.RVY1 + c.RVY2 * dfz + c.RVY3 * gammaStar) * Math.cos(Math.atan(c.RVY4 * alphaStar));
  const SVyk = DVyk * Math.sin(c.RVY5 * Math.atan(c.RVY6 * kappa)) * c.LVYKA;
  const SHyk = c.RHY1 + c.RHY2 * dfz, Eyk = Math.min(c.REY1 + c.REY2 * dfz, 1), Cyk = c.RCY1;
  const Byk = (c.RBY1 + c.RBY4 * gammaStar * gammaStar) * Math.cos(Math.atan(c.RBY2 * (alphaStar - c.RBY3))) * c.LYKA;
  const Gyk = c.RCY1 ? g(Byk, Cyk, Eyk, kappa + SHyk) / g(Byk, Cyk, Eyk, SHyk) : 1;
  const Fy = Gyk * Fy0 + SVyk;
  // ---- Mz0 (4.E31–4.E47, with the 2010 paper variants used by MFeval)
  const FzM = Fz <= 0 ? 0 : Math.max(Fz, c.FZMIN || 0);
  const R0 = c.UNLOADED_RADIUS;
  const Kyap = Kya + 1e-6 * sgn1(Kya);
  const alphar = alphaStar + SHy + SVy / Kyap;
  const alphat = alphaStar + c.QHZ1 + c.QHZ2 * dfz + (c.QHZ3 + c.QHZ4 * dfz) * gammaStar;
  const Bt = (c.QBZ1 + c.QBZ2 * dfz + c.QBZ3 * dfz * dfz) * (1 + c.QBZ4 * gamma + c.QBZ5 * Math.abs(gamma)) * c.LKY / LMUY;
  const Ct = c.QCZ1;
  const Dt = (c.QDZ1 + c.QDZ2 * dfz) * (1 - c.PPZ1 * dpi) * (1 + c.QDZ3 * gamma + c.QDZ4 * gamma * gamma) * FzM * (R0 / Fz0p) * c.LTR;
  const Et = Math.min((c.QEZ1 + c.QEZ2 * dfz + c.QEZ3 * dfz * dfz) * (1 + (c.QEZ4 + c.QEZ5 * gammaStar) * (2 / Math.PI) * Math.atan(Bt * Ct * alphat)), 1);
  const trail = (a) => Dt * Math.cos(Ct * Math.atan(Bt * a - Et * (Bt * a - Math.atan(Bt * a)))) * Math.cos(alphaPrime);
  const t0 = trail(alphat);
  const g0M = mfFy0Gamma0(c, alphaStar, FzM, dfz, dpi, Vcx, useAlphaStar);
  const Br = c.QBZ9 * c.LKY / LMUY + c.QBZ10 * By * Cy, Cr = 1;
  const Dr = FzM * R0 * ((c.QDZ6 + c.QDZ7 * dfz) * c.LRES + ((c.QDZ8 + c.QDZ9 * dfz) * (1 + c.PPZ2 * dpi) + (c.QDZ10 + c.QDZ11 * dfz) * Math.abs(gammaStar)) * gammaStar * c.LKZC) *
    LMUY * sgn1(Vcx) * Math.cos(alphaStar);
  const Mz0 = -t0 * g0M.Fy0 + Dr * Math.cos(Cr * Math.atan(Br * alphar)) * Math.cos(alphaPrime);
  // ---- Combined Mz (4.E71–4.E78 / A54–A56)
  const r2 = (Kxk / Kyap) ** 2 * kappa * kappa;
  const alpharEq = Math.atan(Math.sqrt(Math.tan(alphar) ** 2 + r2)) * sgn1(alphar);
  const alphatEq = Math.atan(Math.sqrt(Math.tan(alphat) ** 2 + r2)) * sgn1(alphat);
  const s = R0 * (c.SSZ1 + c.SSZ2 * (Fy / c.FNOMIN) + (c.SSZ3 + c.SSZ4 * dfz) * gamma) * c.LS;
  const Mzr = Dr * Math.cos(Cr * Math.atan(Br * alpharEq));
  const g0 = mfFy0Gamma0(c, alphaStar, Fz, dfz, dpi, Vcx, useAlphaStar);
  const t = trail(alphatEq) * c.LFZO;
  const Mz = isMF52 ? -t * (Fy - SVyk) + Mzr + s * Fx : -t * (Gyk * g0.Fy0) + Mzr + s * Fx;
  return { Fx0, Fy0, Mz0, Fx, Fy, Mz, mux, muy, Kxk, Kya, t, Mzr, Gxa, Gyk };
}

if (typeof module !== "undefined") module.exports = { parseTir, mfPrepare, mf61, MF_SCALING };
