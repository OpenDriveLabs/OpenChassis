> 📁 Research base — [index](../README.md) · Luau Architecture

# 5. Tests and Validation

## 5.1 What Has ALREADY Been Executed (in This Research, December 18, 2026)
The `Tire/Relaxation` + `Tire/Brush` + `Sim/WheelStep` algorithm was ported **line by line to JavaScript** (`validation/quarter-car-wheel-test.js`) and run as a quarter-car (375 kg, 1 wheel, $F_z$ = 3,679 N, v3-corrected `Sedan` preset, 60 Hz). In addition, `validation/mf61.js` + `validation/validate-mf61.js` validated Magic Formula 6.1 across **1,980 independent points** (`04-tires/19`). This is **not** the Luau code running inside Roblox: it validates the **math**, not syntax or Roblox APIs.

| Test | Result (v3) | Expected | Status |
|---|---|---|---|
| Stationary on a 15% (long.) + 10% (lat.) slope with brake, 10 s | Moved **5.8 mm** (5.1 mm long., 2.7 mm lat.) and stopped; $F_x$ = 546 N | $mg\sin\theta$ = 546 N; no creep | ✅ |
| Launch with 800 N·m | $F_x$ = 2,265 N, saturation u = 0.24 (no wheelspin) | Traction < μF_z | ✅ |
| Launch with 1,500 N·m | Spins; $F_x$ = 3,316 N = sliding μ × F_z | Burnout at sliding force | ✅ |
| Locked-wheel braking from 25 m/s | Stopped in **35.2 m** (2.77 s) | $v^2/(2\mu_{des}g)$ = 35.3 m | ✅ |
| 1,250 N·m brake (below peak) | Still locks up (35.4 m), because past the peak force drops to sliding friction | Physical behavior (why ABS exists) | ✅ |
| **Bug found:** unclamped low-speed damping | Spikes of **−11,870 N** (> μF_z) near stop | ≤ μF_z | ❌ → **fixed** with the total-force clamp (already in the reference code) |
| Alternating ± torque, light wheel (0.4 kg·m²) and stiff tire, **1 substep** | **88** force sign reversals, phantom slip of 26.1 m/s | 12 reversals (from the input) | ❌ unstable |
| Same case, **2 / 4 / 8 substeps** | 42 / **12** / **12** reversals; max slip 6.97 / 3.40 m/s | 12 | ✅ with ≥ 4 |

**Conclusions:**
1. **Substeps: minimum 4** (the preset uses 4).
2. **Clamping total force is mandatory** whenever extra terms are present (damping, camber thrust, etc.).

## 5.2 Core Unit Tests (to Write and Run)
These run outside Roblox (`Core`, `Tire`, `Suspension`, `Steering`, `Aero`, and `Sim` do not touch `game`), in a standalone Luau runtime (e.g. **Lune**, a third-party project) or a test Script in Studio.
| # | Test | Criterion |
|---|---|---|
| U1 | `Units`: 1 N → 0.16269 Rowton; 1 N·m → 0.58105; 1,500 kg → 68.33 RMU | error < 1e-4 |
| U2 | `Brush.force` with sx = sy = 0 | (0, 0, 0) |
| U3 | Slope at the origin: sy = 1e-4 | $F_y / s_y$ ≈ `corneringStiffness` (±1%) |
| U4 | Saturation: sy = 10 | $\lvert F\rvert$ = μ·muSlideRatio·F_z |
| U5 | Locked wheel: vsx = 10, vsy = 0, sx = −1 | $F_x$ < 0 (opposes slip) and $F_y$ ≈ 0 |
| U6 | `Relaxation` steady state: vx = 20, vsx = −2 constant, 200 steps | sx → +0.1 (= κ) |
| U7 | `Relaxation` with dt = 1 s, vx = 100 | No NaN/inf; monotonic |
| U8 | `Spring.force` bump/rebound | bump < rebound; bump stop grows ∝ x² |
| U9 | `Ackermann` with δ = 35° inner, L = 2.7, t = 1.55, k = 1 | outer = 26.5° |
| U10 | `Aero` at 27.78 m/s, CdA = 0.66 | $F_x$ = −312 N |

## 5.3 Vehicle Tests in Studio (Numerical Criteria for This Base)
| # | Maneuver | Criterion with the `Sedan` preset | Reference |
|---|---|---|---|
| V1 | Stationary on a 30% slope, handbrake on | Displacement < 5 cm in 30 s | `04-tires/06` |
| V2 | Stationary on flat ground, no input | Speed < 0.01 m/s, no jitter | same |
| V3 | 100–0 km/h braking without ABS | 36–42 m with locked wheels (sliding μ ≈ 0.9–0.93) | $v^2/2\mu g$ |
| V4 | Coast-down at 100 km/h, neutral | ≈ 0.3 m/s² | `05-aerodynamics/01` §1.3 |
| V5 | 40 m radius skidpad | max $a_y$ ≈ 0.9–1.0 g | `04-tires/03` |
| V6 | Nose dive under 0.8 g braking | ≈ 2.4 kN load transfer to front (read loads) | `02-mass-weight-inertia/02` §2.1 |
| V7 | Body roll at 0.9 g | ≈ 3–4° (with preset anti-roll bars) | same §2.3 |
| V8 | Identical physics at 30, 60, and 144 FPS | < 1% difference in V3 and V5 | `09-roblox-engine/01` |
| V9 | Server authority: drive with 150 ms simulated ping | No snap-backs (rollback) in a straight line | `09-roblox-engine/03` |
| V10 | Hit a 15 cm curb at 50 km/h | Does not launch the car; rim does not clip through | `04-tires/08` |

## 5.4 Calibrating Against GTA 6
Use the protocol in `01-gta6-reference/04-measurement-protocol.md` (record standardized maneuvers in-game and measure) and tune μ, stiffnesses, anti-roll bars, and $C_DA$ until V3–V7 match in Roblox.
