> 📁 Research base — [index](../README.md) · Audits

# Audit — Round 3 (v3: `LFZO`, MF 6.1 Pressure, Tire Catalog, and Synchronization)

## 1. Round 2 Errors Found and Fixed in v3
| Issue in Round 2 | Root Cause | Fix Applied in v3 |
|---|---|---|
| Reference tire numbers (`Sedan_Pac02Tire.tir`) computed with $df_z = 0$ at 4,850 N ($K_{y\alpha} = 85\text{ kN/rad}$, $K_{x\kappa} = 108\text{ kN}$, $\mu_x = 1{,}174$, $\sigma_\kappa = 0{,}81\text{ m}$, $\sigma_\alpha = 0{,}59\text{ m}$) | Ignored the file's `LFZO = 0.81` ($F_{z0}' = 3.928{,}5\text{ N} \Rightarrow df_z = +0{,}2346$ at 4,850 N, as in `ChPac02Tire.cpp`) and used $\alpha$ in radians instead of $\tan\alpha$ | Full port validated in `validation/mf61.js`; all values recomputed ($K_{y\alpha} = 76{,}96\text{ kN/rad}$, $K_{x\kappa} = 114{,}3\text{ kN}$, $\mu_x = 1{,}135$ at $\kappa = 0{,}142$, $\sigma_\kappa = 1{,}00\text{ m}$, $\sigma_\alpha = 0{,}54\text{ m}$) across `04-tires/01..08`, `06-steering/01`, `08-brakes-and-electronics/01`, `10-luau-architecture/04..05`, and `README.md` |
| Drift between `validation/quarter-car-wheel-test.js` (already on v3) and `Config/Presets/Sedan` in `10-luau-architecture/04-reference-code.md` (still on v2) | Previous run interrupted mid-write | Luau preset synchronized with the v3 script (`114000`, `77000`, `muPeak = 1.07`, `muSlideRatio = 0.80`, `loadSensitivity = -0.22`, `relaxX = 1.00`, `relaxY = 0.54`) and results table in `10-luau-architecture/05` updated |
| Open gap for classes D and E of the European $C_{rr}$ label (`04-tires/07`) | Only A–C had been checked in Round 2 | Checked Annex I, Part A of Reg. (EU) 2020/740 for C1 tires: **D = 9.1–10.5 N/kN** and **E ≥ 10.6 N/kN** |

## 2. Independent Validations Executed in This Round
| Check | Comparison Source | Result |
|---|---|---|
| `validation/mf61.js` + `validation/validate-mf61.js` | 1,980 points from `samvedh4502/mf61-tyre-model` (`sample.tir` / `ExternData`, BSD-2) | $F_{x0}$ and $F_x$: **0.0000 N** error; $F_{y0}$ ($\gamma = 0$): **≤ 0.004 N** (≤ 0.64 N with $\gamma \ne 0$); $M_{z0}$ ($\gamma = 0$): **≤ 0.24 N·m** (`04-tires/19` §19.3) |
| Quarter-car simulation v3 (`quarter-car-wheel-test.js`) | Analytical solutions ($mg\sin\theta$, $\mu_{des}F_z$, $v^2/2\mu_{des}g$) | 15%+10% slope: **5.8 mm** and stops ($F_x = 546\text{ N}$); locked braking from 25 m/s: **35.2 m** vs. **35.3 m** theoretical; ≥ 4 substeps eliminate spurious reversals (**88 → 12**) |
| Nominal ETRTO size `245/40 R18` vs. `Sedan_Pac02Tire.tir` | ISO 4000-1 ($R_0 = 0{,}3266\text{ m}$) vs. `UNLOADED_RADIUS = 0.344 m` | Discrepancy documented in `04-tires/09` §9.2: the Chrono sample `.tir` has an unloaded radius close to a `245/45 R18` ($0{,}3389\text{ m}$ + crown); documented the rule to always prioritize `UNLOADED_RADIUS` when a `.tir` is available |

## 3. Thematic Expansion Completed (`04-tires/09` to `19`)
11 chapters were added covering: ISO 4000-1/ETRTO sizes and UTQG (`09`), bias-ply/radial/run-flat/NPT constructions (`10`), catalog of compounds plus off-road/winter/drag (`11`), tires in GTA 6 and RAGE `handling.meta` (`12`), self-aligning torque $M_z$ and *bore torque* (`13`), tandem-cam enveloping and ISO 8608 roads (`14`), toroidal motorcycle tires (`15`), trucks/duals/monster trucks/*airing down* (`16`), *thread-safe* audio/smoke/skidmarks (`17`), `.tir` file anatomy and licensing (`18`), and complete MF 6.1 pressure study + validation (`19`).
