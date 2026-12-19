> 📁 Research knowledge base — [index](../README.md) · Tires

# 18. `.tir` files (industry standard), open data, and open-source projects

## 18.1 Anatomy of a `.tir` file (TeimOrbit / ADAMS / TNO format) [TEXTBOOK: Pacejka Appendix 3; ADAMS/Chrono docs]
`.tir` files are key-value text files divided into `[SECTION]` blocks, with comments prefixed by `$` or `!` (our `parseTir` parser in `validation/mf61.js` reads this format directly):

| `.tir` Section | Key parameters | Practical import caveat |
|---|---|---|
| `[UNITS]` | `LENGTH = 'meter'`, `FORCE = 'newton'`, `ANGLE = 'radians'`, `MASS = 'kg'` | Some older files use `'mm'` — always verify before use! |
| `[MODEL]` | `FITTYP`, `LONGVL` ($V_0$), `VXLOW` | `FITTYP = 6` or `21` → **MF 5.2 (PAC2002)**; `FITTYP = 61` → **MF 6.1 (with pressure)**; `FITTYP = 62` → **MF 6.2** |
| `[DIMENSION]` | `UNLOADED_RADIUS` ($R_0$), `WIDTH` ($b$), `ASPECT_RATIO`, `RIM_RADIUS` | Measured physical tire dimensions |
| `[OPERATING_CONDITIONS]` | `INFLPRES` ($p$), `NOMPRES` ($p_0$, MF 6.1+) | MF 5.2 files often omit `NOMPRES` (`mfPrepare` assumes $dp_i = 0$) |
| `[VERTICAL]` | `FNOMIN` ($F_{z0}$), `VERTICAL_STIFFNESS` ($C_z$), `VERTICAL_DAMPING`, `PFZ1` | **Always multiply `FNOMIN` by `LFZO`** (`19` §19.2)! |
| `[SCALING_COEFFICIENTS]` | `LFZO`, `LMUX`, `LMUY`, `LKX`, `LKY`, `LKYC`, `LTR`... | If a calibrated file has `LFZO ≠ 1` (like Chrono's `0.81`!), ignoring it breaks every curve! |
| `[LONGITUDINAL_COEFFICIENTS]` | `PCX1`, `PDX1..3`, `PEX1..4`, `PKX1..3`, `PHX1..2`, `PVX1..2`, `PPX1..4` | Pure force $F_{x0}$ (plus `RBX*`, `RCX1`, `REX*`, `RHX1` for combined $G_{x\alpha}$) |
| `[LATERAL_COEFFICIENTS]` | `PCY1`, `PDY1..3`, `PEY1..5`, `PKY1..7`, `PHY1..3`, `PVY1..4`, `PPY1..5` | ISO-W/ADAMS convention: `PKY1 < 0` (`03` §3.4.3); combined terms in `RBY*`, `RCY1`, `REY*`, `RVY*` |
| `[ALIGNING_COEFFICIENTS]` | `QBZ1..10`, `QCZ1`, `QDZ1..11`, `QEZ1..5`, `QHZ1..4`, `SSZ1..4`, `PPZ1..2` | Pneumatic trail $t$, residual torque $M_{zr}$, and moment arm $s$ (`13` §13.2) |
| `[TURNSLIP_...]` / `[STRUCTURAL]` | `PTX1..3`, `PTY1..2` (MF 5.2) or carcass stiffnesses `LONGITUDINAL_STIFFNESS` / `LATERAL_STIFFNESS` (MF 6.1) | In MF 6.1+, $\sigma_\kappa = K_{x\kappa}/C_{Fx}$ and $\sigma_\alpha = K_{y\alpha}/C_{Fy}$ replace `PTX/PTY` |

## 18.2 Where to obtain real `.tir` files and parameters legally (licenses verified)
| Source / Repository | License | Contents | Allowed in a commercial Roblox game? |
|---|---|---|---|
| **Project Chrono** (`projectchrono/chrono` → `data/vehicle/`) | **BSD-3** | `sedan/tire/Sedan_Pac02Tire.tir` (passenger), `hmmwv/tire/HMMWV_Pac02Tire.tir`, `HMMWV_TMeasyTire.json`, `HMMWV_FialaTire.json`, `MAN_5t` truck (TMeasy) | ✅ Yes (retain BSD-3 notice when distributing derived code/data) |
| **ExternData** (`beutlich/ExternData`, Modelica) | **BSD-2** | Full MF 5.2 / 6.1 `.tir` examples with aligning and pressure coefficients (source of `sample.tir` used in `validation/validate-mf61.js`) | ✅ Yes |
| **MFeval** (Marco Furlan, MATLAB) / **MFeval.jl** (`matheusft/MFeval_julia`) | **BSD-3 / MIT** | TNO-compatible MF 5.2 / 6.1 / 6.2 reference evaluator; architecture followed in `validation/mf61.js` | ✅ Yes (MIT notice already included in `validation/mf61.js`) |
| **mf61-tyre-model** (`samvedh4502/mf61-tyre-model`) | **MIT** | `data/sample.tir` + `data/mf61_reference.csv` with **1,980 cross-reference points** | ✅ Yes (used in our validation suite) |
| **Pacejka (2012), *Tire and Vehicle Dynamics*, 3rd ed., Appendix 3** | Textbook | Complete example passenger-car coefficient set (MF 6.1, including pressure, *turn slip*, and combined slip) printed in the book | ✅ Yes (scientific reference for calibration) |
| **FSAE Tire Testing Consortium (TTC — Calspan TIRF)** | **Restricted to enrolled university teams** | Raw flat-track measurements for dozens of Hoosier/Goodyear/Continental Formula SAE tires | ❌ Do not redistribute raw data; requires academic membership |

> ⚠️ **Be careful with `.tir` packs from modding communities (Assetto Corsa, rFactor, Automobilista):** many were extracted from commercial games or confidential manufacturer reports. Use **only** the BSD/MIT/textbook sets above to derive your presets!

## 18.3 Recommended offline pipeline: `.tir` → `mf61.js` → Luau preset (`Brush` / `TMeasy`)
You do **not** need to run 120 MF equations inside Roblox at 240 Hz per wheel. Use `validation/mf61.js` on your PC as an **offline calibration bench**:
1. Load the `.tir` file with `const c = mfPrepare(parseTir(text))`.
2. Evaluate at nominal load $F_{z,\text{nom}}$ ($\alpha = 0.001\text{ rad}$, sweep $\alpha \in [0^\circ, 25^\circ]$ and $\kappa \in [0, 1]$) plus at $0.5 F_{z,\text{nom}}$ and $1.5 F_{z,\text{nom}}$.
3. Read the 7 physical numbers for `TireParams` (`10-luau-architecture/03-module-contracts.md`) directly:
   - `slipStiffnessX` = `Kxk`, `corneringStiffness` = `|Kya|`
   - `muPeak` ≈ weighted average of peak $\mu_y$ and $\mu_x$ (or separate values if using `TMeasy`, `03` §3.5.1)
   - `muSlideRatio` = $F(\text{high slip}) / F_{\text{peak}}$
   - `loadSensitivity` = relative slope of $\mu(F_z)$ around `nominalLoad`
   - `relaxX`, `relaxY` from the `PTX/PTY` formulas (MF 5.2) or $K/C_{\text{carcass}}$ (MF 6.1).
