// quarter-car-wheel-test.js — JS port of Tire/Relaxation + Tire/Brush + Sim/WheelStep logic (10-luau-architecture/04-reference-code.md),
// using the v3-corrected Sedan preset. Run: bun validation/quarter-car-wheel-test.js (or node). Results from 2026-12-18 in 10-luau-architecture/05-tests-and-validation.md.

function makeTire(o) { return Object.assign({radius:0.344, Cz:280835, cx:114000, cy:77000, mu:1.07, slide:0.80, ls:-0.22, fz0:4850, rx:1.00, ry:0.54, crr:0.010, I:1.0, cLow:7300, v1:1, v2:3}, o||{}); }

function smooth(a,b,x){const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);}

function brushMu(p,fz,ms){ return p.mu*Math.max(0.3,1+p.ls*(fz-p.fz0)/p.fz0)*ms; }

function brushForce(p,fz,ms,sx,sy,vsx,vsy){ if(fz<=0) return [0,0,0]; const mu0=brushMu(p,fz,ms); const fxl=p.cx*sx, fyl=p.cy*sy; const fl=Math.hypot(fxl,fyl); if(fl<1e-9) return [0,0,0]; const u=fl/(3*mu0*fz); const s=smooth(0,1,u); const mu=mu0+(mu0*p.slide-mu0)*s; const w=1-Math.min(u,1); const f=mu*fz*(1-w*w*w); let dx=fxl/fl, dy=fyl/fl; const vs=Math.hypot(vsx,vsy); if(vs>1e-3){dx+=(-vsx/vs-dx)*s; dy+=(-vsy/vs-dy)*s; const n=Math.hypot(dx,dy); if(n>1e-9){dx/=n; dy/=n;}} return [f*dx,f*dy,u]; }

function relaxStep(p,s,vx,vsx,vy,h){ const a=Math.abs(vx); s.u=(s.u-vsx*h)/(1+a*h/p.rx); s.v=(s.v-vy*h)/(1+a*h/p.ry); return [s.u/p.rx, s.v/p.ry]; }

function relaxClamp(p,s,fz,mu){ const fx=p.cx*s.u/p.rx, fy=p.cy*s.v/p.ry; const n=Math.hypot(fx,fy), lim=3*mu*fz; if(n>lim){ s.u*=lim/n; s.v*=lim/n; } }

function omegaStep(I,w,T,Tf,h){ const w1=w+T/I*h; const cap=Tf/I*h; if(Math.abs(w1)<=cap) return 0; return w1-Math.sign(w1)*cap; }

function wheelRun(p,s,vx,vy,fz,ms,cs,Td,Tb,dt,n){ const h=dt/n; if(fz<=0){ for(let i=0;i<n;i++) s.w=omegaStep(p.I,s.w,Td,Tb,h); s.u=0; s.v=0; return [0,0,0]; } const re=p.radius-(fz/p.Cz)/3; const mu0=brushMu(p,fz,ms); const lim=mu0*fz; const low=1-smooth(p.v1,p.v2,Math.abs(vx)); const trr=p.crr*cs*fz*re; let sfx=0,sfy=0,sat=0; for(let i=0;i<n;i++){ const vsx=vx-s.w*re; const [sx,sy]=relaxStep(p,s,vx,vsx,vy,h); let [fx,fy,u]=brushForce(p,fz,ms,sx,sy,vsx,vy); if(low>0){fx-=p.cLow*vsx*low; fy-=p.cLow*vy*low;} const fn=Math.hypot(fx,fy); if(fn>lim){fx*=lim/fn; fy*=lim/fn;} relaxClamp(p,s,fz,mu0); s.w=omegaStep(p.I,s.w,Td-fx*re,Tb+trr,h); sfx+=fx; sfy+=fy; if(u>sat) sat=u; } return [sfx/n,sfy/n,sat]; }

function quarterCar(p, cfg) { // 1 wheel, mass m, optional inclined plane; returns final state and metrics
  const m = cfg.m||375, dt = 1/60, g = 9.81; const st = {u:0, v:0, w: cfg.w0||0}; let vx = cfg.v0||0, vy = 0, x = 0, y = 0, flips = 0, prevFx = 0, maxSlip = 0, stopT = null, maxF = 0;
  const fz = m*g*Math.cos(Math.atan(cfg.slopeX||0));
  for (let k = 0; k < cfg.steps; k++) { const t = k*dt; const Td = typeof cfg.Td === "function" ? cfg.Td(k) : (cfg.Td||0);
    const [fx, fy] = wheelRun(p, st, vx, vy, fz, 1, 1, Td, cfg.Tb||0, dt, cfg.n||4);
    const gx = -m*g*Math.sin(Math.atan(cfg.slopeX||0)), gy = -m*g*Math.sin(Math.atan(cfg.slopeY||0));
    vx += (fx+gx)/m*dt; vy += (fy+gy)/m*dt; x += vx*dt; y += vy*dt;
    if (!isFinite(vx)) return {nan: k};
    if (Math.sign(fx) !== Math.sign(prevFx)) flips++; prevFx = fx; maxF = Math.max(maxF, Math.hypot(fx, fy));
    maxSlip = Math.max(maxSlip, Math.abs(st.w*(p.radius-(fz/p.Cz)/3) - vx));
    if (cfg.stopAt && stopT === null && vx <= 0.01 && k > 2) { stopT = t; break; } }
  return {vx: +vx.toFixed(3), x: +x.toFixed(4), y: +y.toFixed(4), omega: +st.w.toFixed(2), flips, maxSlip: +maxSlip.toFixed(2), stopT, maxF: Math.round(maxF), fz: Math.round(fz)};
}

function runAllTests() {
  const P = makeTire(); const R0e = P.radius - (375*9.81/P.Cz)/3;
  const out = {};
  out.slope = quarterCar(P, {steps: 600, slopeX: 0.15, slopeY: 0.10, Tb: 3000});
  out.launch800 = quarterCar(P, {steps: 300, Td: 800});
  out.launch1500 = quarterCar(P, {steps: 300, Td: 1500});
  out.locked = quarterCar(P, {steps: 600, v0: 25, w0: 25/R0e, Tb: 5000, stopAt: true});
  const muSl = brushMu(P, 375*9.81, 1)*P.slide; out.lockedTheory = +(25*25/(2*muSl*9.81)).toFixed(2);
  out.brake1250 = quarterCar(P, {steps: 600, v0: 25, w0: 25/R0e, Tb: 1250, stopAt: true});
  const hard = makeTire({I: 0.4, cx: 200000, rx: 0.4});
  out.substeps = Object.fromEntries([1,2,4,8].map(n => [n, quarterCar(hard, {steps: 240, v0: 30, w0: 30/R0e, Td: k => (Math.floor(k/20)%2) ? 900 : -600, n})]));
  return out;
}

console.log(JSON.stringify(runAllTests(), null, 1));
