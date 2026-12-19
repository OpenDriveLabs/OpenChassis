# Research Base — GTA 6-Level Vehicle Physics for Roblox

Research corpus reorganized into focused, single-topic documents for ongoing reference.
Updated **December 18, 2026 (round v3)**. Every substantive claim carries a confidence badge ([methodology and badges](00-methodology/confidence-badges-and-method.md)).

> **Code status:** no Luau code in this research base has been executed in Roblox Studio. The wheel/tire math (`Relaxation` + `Brush` + `WheelStep`) and the full Magic Formula 5.2/6.1/6.2 evaluator (`validation/mf61.js`, validated across 1,980 points) were executed outside Roblox ([results](10-luau-architecture/05-tests-and-validation.md) and [MF 6.1 validation](04-tires/19-mf61-pressure-study-and-validation.md)).

## Where to Start
| Goal | Reading order |
|---|---|
| Understand tires (primary focus) | `04-tires` 01 → 02 → 03 → 04 → 06 → 11 → 12 → 19 |
| Give the car GTA-style "weight" | `02-mass-weight-inertia` 01 → 02 → 04, then `03-suspension/01` |
| Understand aerodynamics | `05-aerodynamics` 01 → 02 → 03 → 05 |
| Start coding in Roblox | `00-methodology/units-and-conventions.md` → `09-roblox-engine` 01 → 02 → `10-luau-architecture` 01 → 03 → 04 |
| Fix a vehicle bug in Roblox | [09-roblox-engine/05](09-roblox-engine/05-known-issues-and-fixes.md) |
| Check what is verified fact about GTA 6 | `01-gta6-reference` 01 → 02 and `04-tires/12` |

## Index
### 00 — Methodology
- [Confidence badges and rules](00-methodology/confidence-badges-and-method.md)
- [Roblox↔SI units, axes, and slip convention](00-methodology/units-and-conventions.md)

### 01 — GTA 6 Reference
- [Official facts on vehicle physics](01-gta6-reference/01-official-facts.md)
- [Suspension and systems in the game](01-gta6-reference/02-in-game-suspension.md)
- [RAGE: `handling.meta` and flags](01-gta6-reference/03-rage-handling-meta.md)
- [In-game measurement protocol](01-gta6-reference/04-measurement-protocol.md)

### 02 — Mass, Weight, and Inertia
- [Mass, CG, distribution, rollover, unsprung mass](02-mass-weight-inertia/01-mass-cg-distribution.md)
- [Load transfer (longitudinal, lateral, per axle)](02-mass-weight-inertia/02-load-transfer.md)
- [Yaw, roll, and pitch inertia; dynamic index](02-mass-weight-inertia/03-inertia.md)
- [Mass, CG, and inertia in Roblox (ballast, Massless, gravity)](02-mass-weight-inertia/04-mass-in-roblox.md)

### 03 — Suspension
- [Fundamentals and formulas](03-suspension/01-fundamentals-and-formulas.md)
- [Suspension type catalog](03-suspension/02-suspension-catalog.md)
- [Simulation by type (Luau)](03-suspension/03-simulation-by-type.md)

### 04 — Tires (primary focus)
- [1. How tires work (rubber, contact patch, v3 reference values)](04-tires/01-how-tires-work.md)
- [2. Kinematics and slip (κ, α, wheel dynamics)](04-tires/02-kinematics-and-slip.md)
- [3. Force models: brush, Fiala, Magic Formula (real coefficients), TMeasy](04-tires/03-force-models.md)
- [4. Combined slip (friction circle)](04-tires/04-combined-slip.md)
- [5. Load, pressure, camber, temperature, wear](04-tires/05-load-pressure-camber-temperature.md)
- [6. Transient response, low speed, standstill](04-tires/06-transient-and-low-speed.md)
- [7. Rolling resistance, surfaces, water, terrain](04-tires/07-rolling-resistance-surfaces-water.md)
- [8. Obstacle contact, visual deformation, flat tire](04-tires/08-contact-deformation-damage.md)
- [9. Sizes, official markings (ISO/ETRTO, UTQG), and derived geometry](04-tires/09-sizes-markings-and-geometry.md)
- [10. Real constructions: bias-ply, radial, run-flat, and airless (NPT)](04-tires/10-radial-bias-runflat-npt-constructions.md)
- [11. Complete catalog of tire categories and compounds](04-tires/11-tire-types-and-compounds-catalog.md)
- [12. Tires in GTA 6 and RAGE engine data (`handling.meta`)](04-tires/12-tires-in-gta6-and-rage.md)
- [13. Self-aligning torque ($M_z$), pneumatic trail, and feedback](04-tires/13-self-aligning-torque-and-feedback.md)
- [14. Short-wavelength obstacle enveloping and rough roads (MF-Swift / ISO 8608)](04-tires/14-enveloping-and-rough-roads.md)
- [15. Motorcycle and two-wheel tires (lean up to 55–60°)](04-tires/15-motorcycle-and-two-wheel-tires.md)
- [16. Heavy, dual-wheel, monster truck, agricultural, and aircraft tires](04-tires/16-heavy-offroad-and-specialty-tires.md)
- [17. Audio, smoke, skidmarks, particles, and sparks](04-tires/17-audio-smoke-skidmarks-and-vfx.md)
- [18. `.tir` files, open databases, and open-source projects](04-tires/18-open-data-tir-files-and-open-source.md)
- [19. MF 6.1 pressure study, `LFZO` audit, and validation (`mf61.js`)](04-tires/19-mf61-pressure-study-and-validation.md)

### 05 — Aerodynamics
- [How it works (drag, lift, top speed)](05-aerodynamics/01-how-it-works.md)
- [Real $C_D$ and drag-area data](05-aerodynamics/02-drag-coefficient-and-area-data.md)
- [Downforce, diffuser, ground effect, balance](05-aerodynamics/03-downforce-and-ground-effect.md)
- [Wind, crosswind, slipstream/drafting](05-aerodynamics/04-wind-and-slipstream.md)
- [Aero in Roblox: native forces vs. custom model](05-aerodynamics/05-aerodynamics-in-roblox.md)

### 06–08 — Steering, Powertrain, Brakes
- [Steering: Ackermann, understeer, gamepad steering assist, motorcycles](06-steering/01-geometry-and-power-steering.md)
- [Engine, clutch, transmission, differentials, AWD](07-powertrain/01-engine-transmission-differential.md)
- [Brakes, ABS, TCS, ESC, handbrake](08-brakes-and-electronics/01-brakes-abs-tcs-esc.md)

### 09 — Roblox Engine (verified against docs on 2026-12-18)
- [Solver, timestep, BindToSimulation](09-roblox-engine/01-solver-timestep-and-fixed-simulation.md)
- [Simulation-accessible APIs and thread safety](09-roblox-engine/02-simulation-apis-and-thread-safety.md)
- [Networking: server authority vs. network ownership](09-roblox-engine/03-networking-authority-and-replication.md)
- [Applying forces and reading contact](09-roblox-engine/04-applying-forces-and-contact.md)
- [16 known issues and fixes](09-roblox-engine/05-known-issues-and-fixes.md)

### 10 — Luau Architecture
- [Folder structure: where each script lives](10-luau-architecture/01-folder-structure.md)
- [Modern Luau (Dec 2026): what to use and what to avoid](10-luau-architecture/02-modern-luau.md)
- [Module contracts and types](10-luau-architecture/03-module-contracts.md)
- [Typed reference code](10-luau-architecture/04-reference-code.md)
- [Tests and validation](10-luau-architecture/05-tests-and-validation.md)

### 11–12 — References, Scripts, and Audits
- [Studies and books](11-references/01-studies-and-books.md) · [Open source](11-references/02-open-source.md)
- Validation scripts: [mf61.js](validation/mf61.js) · [validate-mf61.js](validation/validate-mf61.js) · [quarter-car-wheel-test.js](validation/quarter-car-wheel-test.js)
- [Audit round 1 (suspension and sources)](12-audits/01-audit-round-1-suspension-and-sources.md) · [Round 2 (tires, aero, mass, Roblox)](12-audits/02-audit-round-2.md) · [Round 3 (v3: LFZO, MF 6.1 pressure, tire catalog)](12-audits/03-audit-round-3-v3.md)

### Omitted Archive
Raw unverified archives (`99-arquivo-original` from the original Portuguese research dump — parts I–IX plus raw bibliography) are intentionally omitted from this repository. All verified and audited findings have been incorporated into the topic documents above and reviewed in the round 1–3 audits under `12-audits/`.

## Reference Vehicle and Tire Used in Examples
- **Vehicle:** 1,500 kg, wheelbase 2.70 m, CG 1.20 m behind the front axle and 0.55 m high, track 1.55 m, $C_D \cdot A = 0.66\text{ m}^2$.
- **Tire (recalculated in v3 with `LFZO = 0.81`):** 245/40 R18 (`Sedan_Pac02Tire.tir` from Project Chrono, BSD-3, at $F_z = 4,850\text{ N}$): $K_{y\alpha} = 76.96\text{ kN/rad}$, $K_{x\kappa} = 114.3\text{ kN}$, peak lateral $\mu_y = 0.972$ at $10.6^\circ$ ($\alpha > 0$; $1.042$ at $-11.8^\circ$ due to $S_{Vy}$; $D_y/F_z = 1.007$), peak longitudinal $\mu_x = 1.135$ at $\kappa = 0.142$, $\sigma_\alpha = 0.54\text{ m}$, $\sigma_\kappa = 1.00\text{ m}$.

## Known Gaps
- GTA 6 internals are not public; `gtadb.net` blocks automated access (GTA 6 suspension/tire fields are unconfirmed).
- Tire temperature (3-node model) and brake thermal fade: equations are ready, but thermal masses/coefficients are tuning parameters **[UNVERIFIED]** (pressure dependency is already modeled via MF 6.1 in `04-tires/19-mf61-pressure-study-and-validation.md`).
- Luau code has not been executed in Studio; `if local` syntax and per-player `InputAction` placement still need verification.
