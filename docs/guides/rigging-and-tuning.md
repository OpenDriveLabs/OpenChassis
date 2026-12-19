# Vehicle Rigging & Tuning Guide (v1.0.0)

This guide defines the exact Roblox `Model` contract required by OpenChassis and explains how to calibrate a `VehicleTune` for realistic, frame-rate-invariant handling.

---

## 1. Vehicle Model Contract

OpenChassis drives every vehicle centrally from `ReplicatedStorage.OpenChassis.Core`. Vehicles are pure data models—never place scripts inside a car.

### Mandatory Invariants

| Requirement | Exact Value | Verified By |
|---|---|---|
| `CollectionService` tag | **`Vehicle`** on the root `Model` | `VehicleRegistry` |
| `TuneId` attribute | Non-empty `string` on the root `Model` (e.g. `"Default"`) | `VehicleRig.resolve` & `Tunes.get` |
| Scripts inside `Model` | **Zero (`0`)** `Script`, `LocalScript`, or `ModuleScript` descendants | `VehicleRig.hasZeroScripts` |
| `Model.PrimaryPart` | Set to the root chassis part (`Body` primary part or `DriveSeat`) | Spawning / `PivotTo` |
| Visual mesh mass | `Massless = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false` | Prevents high CG & curb snagging |
| Native fluid drag | `EnableFluidForces = false` on all vehicle `BasePart`s | Avoids double-counting custom aero |

### Model Hierarchy

#### v1.0.0 Runtime Rig (`VehicleRig.resolve`)

The current v1.0.0 server initializer (`ChassisInitializer` + `WheelRigBuilder`) resolves the following hierarchy:

```text
MyCar (Model)                        ← Tag: "Vehicle", Attribute: TuneId = "Default", PrimaryPart set
├─ DriveSeat (VehicleSeat)           ← Driver seat; defines local forward (-Z), right (+X), up (+Y)
├─ Body (Model)                      ← Welded to DriveSeat; hosts runtime #Weight & #CollisionHull
│  └─ Visual (Model)                 ← All decorative MeshParts (Massless = true, CanCollide = false)
├─ Wheels (Folder or Model)          ← Wheel BaseParts positioned at design ride height
│  ├─ FL (BasePart)                  ← Front-Left  (radius derived from Size.Y * 0.5)
│  ├─ FR (BasePart)                  ← Front-Right
│  ├─ RL (BasePart)                  ← Rear-Left
│  └─ RR (BasePart)                  ← Rear-Right  (or F / R for two-wheelers)
│     ├─ Parts / WheelFixed / Fixed  ← Optional visual rim/tire sub-parts (welded to wheel, Massless)
│     └─ SuspensionFixed             ← Optional caliper/upright sub-parts (welded to DriveSeat)
└─ Misc (Model, optional)            ← Extra non-body accessories (welded to DriveSeat)
```

> **Note on Pure-SI Physics Chassis Naming (v2.0 Ballast Pipeline):** When building vehicles for the pure-SI `InertiaBallast` / `Adapters` pipeline (`docs/research/02-mass-weight-inertia/04-mass-in-roblox.md`), use `Body` (`BasePart`, `PrimaryPart`) as the low-density physics collision box, `Ballast_Center` / `Ballast_Front` / `Ballast_Rear` invisible high-density ballast parts, a `Visual` (`Massless = true`) mesh `Model`, and `Wheel_FL` / `Wheel_FR` / `Wheel_RL` / `Wheel_RR` wheel mounts. In both layouts, visual meshes stay strictly `Massless = true` and the vehicle `Model` contains zero scripts.

### Orientation & Alignment Rules

- **Local vehicle axes:** Forward is **`-Z`** (`LookVector`), Right is **`+X`** (`RightVector`), Up is **`+Y`** (`UpVector`). See [Units & Conventions](../physics/units-and-conventions.md).
- **Wheel sizing:** `WheelRigBuilder` reads `wheel.Size.Y * 0.5` (converted via `Units.studsToMeters`) as the physical wheel radius in meters. Keep `Size.Y == Size.Z` on cylinder/mesh wheel parts so visual roll matches contact radius.
- **Collision hull:** `ChassisInitializer` sets existing parts `Massless = true`, builds `#Weight` for calibrated mass/CG, generates `#CollisionHull` for clean track clearance, welds `Body`/`Misc` to `DriveSeat`, and attaches visual `Motor6D` (`WheelVisualMotor`) per wheel.
- **Place settings:** Set `Workspace.PhysicsSteppingMethod = Fixed`.

---

## 2. Registering a Custom Tune

Tunes live in `ReplicatedStorage/OpenChassis/Core/Shared/Tunes` and conform to `VehicleTune` in `TuneTypes.luau` (and `PhysicsTuneTypes.luau`). Clone `Default` and override only what your car needs:

```luau
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage.OpenChassis.Core)

local defaultTune = Core.Tunes.get("Default") :: Core.VehicleTune
local sportTune = table.clone(defaultTune)
sportTune.Weight = 1450
sportTune.WeightDist = 48
sportTune.ShapecastSuspension = table.clone(defaultTune.ShapecastSuspension)
sportTune.ShapecastSuspension.FrontFrequencyHz = 2.0
sportTune.ShapecastSuspension.RearFrequencyHz = 2.1

Core.Tunes.register("SportCoupe", sportTune)
```

`Tunes.validate(tune)` rejects tunes that violate:
- `Weight > 0` and `#WeightBSize == 3`
- `FinalDrive > 0` and `#Ratios >= 3` (at least Reverse, Neutral, and 1st gear)
- `Redline > IdleRPM` (when `Engine == true`)
- `#TransModes >= 1`

Register custom tunes on **both server and client** before spawning vehicles with `TuneId = "SportCoupe"`.

---

## 3. Core Tuning Parameters (`TuneTypes.luau` & `PhysicsTuneTypes.luau`)

All modern simulation blocks inside `VehicleTune` operate strictly in **SI units** (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`).

### 3.1 Mass, CG, Gravity Compensation & 3D Inertia

| Field (`VehicleTune`) | Default | Unit | Effect |
|---|---|---|---|
| `Weight` | `1440` | `kg` | Target total chassis mass (converted to RMU via `1 RMU = 21.952 kg`) |
| `WeightDist` | `44` | `%` front | Static front weight share (`55` = front-heavy sedan, `45` = mid-engine) |
| `CGHeight` | `0.12` | `studs` | Vertical offset of `#Weight` relative to the axle centerline |
| `WeightBSize` | `{1900, 1303, 4545}` | `mm` | `{width, height, length}` of the `#Weight` ballast brick |
| `GravComp` | `35` | `stud/s²` | Target effective gravity (`35 stud/s² ≈ 9.8 m/s²` when `Workspace.Gravity = 196.2`) |

**Inertia & Rollover Targets (`InertiaBallast`):**
- **Yaw inertia:** $I_{zz} = DI \cdot m \cdot a \cdot b$ where road cars sit at dynamic index $DI \approx 0.85\text{–}1.05$ (`2,700 kg·m²` for the 1,500 kg reference sedan). Too little $I_{zz}$ makes cars spin like tops.
- **Static Stability Factor:** $SSF = t / (2 h_{CG})$. Keep $h_{CG}$ around `0.45 m` (sports), `0.55 m` (sedan), or `0.72 m` (SUV). Use `InertiaBallast.solveBallastInto` when placing front/rear/center ballast parts to hit exact `Izz` and CG height within Roblox's `100 RMU/stud³` (`100,000 kg/m³`) density limit.

### 3.2 Suspension (`tune.ShapecastSuspension` & `tune.Simcade.arbCamber`)

OpenChassis calibrates spring stiffness and damping automatically from **mass-invariant natural frequency** ($k = m_{\text{corner}} (2\pi f)^2$) and **damping ratio** ($c = 2 \zeta m_{\text{corner}} \omega_n$), so changing `Weight` keeps ride sag and handling feel consistent.

| Field | Default | Recommended Range | Tuning Effect |
|---|---|---|---|
| `FrontFrequencyHz` / `RearFrequencyHz` | `1.55` / `1.65` | `1.1–1.5` comfort · `1.6–2.2` sport · `2.3–3.0` track | Higher Hz = stiffer springs, less pitch/roll, less static sag |
| `FrontDampingBump` / `RearDampingBump` | `0.52` / `0.52` | `0.30–0.60` ($\zeta$) | Controls compression speed over bumps and brake dive rate |
| `FrontDampingRebound` / `RearDampingRebound` | `0.80` / `0.80` | `0.55–0.90` ($\zeta$) | Controls extension settling; typically higher than bump |
| `FrontRestLengthMeters` / `RearRestLengthMeters` | `0.42` / `0.42` | `0.25–0.55` m | Unloaded suspension travel; must comfortably exceed static sag |
| `BumpStopRatio` / `BumpStopStiffnessRatio` | `0.82` / `2.5` | `0.75–0.90` / `2.0–8.0` | Progressive end-of-travel cushion before full bottom-out |
| `frontArbStiffnessNm` / `rearArbStiffnessNm` | `16000` / `13500` | `8000–35000` N/m | Higher front share increases **understeer**; higher rear share increases **oversteer** |
| `frontStaticCamberDeg` / `rearStaticCamberDeg` | `-1.2` / `-0.8` | `-3.0` to `0.0` deg | Negative camber adds cornering thrust under roll |
| `frontCamberGainDegPerM` / `rearCamberGainDegPerM` | `-10.0` / `-8.0` | `-16.0` to `-4.0` deg/m | Dynamic negative camber gained per meter of bump compression |

### 3.3 Tires — Pacejka & Magic Formula 6.1 (`tune.Simcade`)

Select a base compound via `tune.Simcade.tireCompound`: `"Street"`, `"Sport"`, `"SemiSlick"`, `"Slick"`, `"Drift"`, or `"OffRoad"` (resolved against surface material and wetness in `SurfaceMap`).

| Field (`tune.Simcade.pacejkaTire`) | Default | Meaning & Guidance |
|---|---|---|
| `pacejkaB` / `pacejkaC` / `pacejkaD` / `pacejkaE` | `11.0` / `1.65` / `1.18` / `0.55` | Stiffness `B`, shape `C` (`<= 2`), peak grip `D`, curvature `E` (`<= 1`) |
| `optimalSlipRatio` / `optimalSlipAngleRad` | `0.12` / `0.14` | Peak longitudinal slip ($\kappa \approx 12\%$) and peak slip angle ($\alpha \approx 8°$) |
| `referenceLoadN` / `loadSensitivity` | `3530` / `0.18` | Nominal corner load $F_{z0}$ and friction drop rate as load increases (drives ARB balance!) |
| `camberThrustCoeff` / `camberGripLoss` | `0.25` / `1.2` | Lateral force from camber angle and peak grip penalty at extreme camber |
| `wheelInertiaKgm2` / `rollingResistanceCoeff` | `1.4` / `0.015` | Rotational wheel inertia (0.7–1.5 kg·m²); rolling drag $C_{rr}$ (~0.010–0.015) |
| `lowSpeedThresholdMs` / `lowSpeedLatDampingRate` / `restLongDampingRate` | `2.0` / `14.0` / `10.0` | Standstill stability blend preventing low-speed jitter and slope creep |

> **Magic Formula 6.1 (`MagicFormula61` & `TireRelaxation`):** For `.tir`-calibrated v2.0 tires, set nominal load scaling `LFZO = 0.81` and inflation pressure `p` (kPa) so normalized pressure `dpi = (p - p0) / p0` scales cornering stiffness ($K_{y\alpha}$) and peak friction ($\mu_x, \mu_y$). Always pair MF 6.1 with implicit carcass relaxation (`relaxX`, `relaxY`) and `>= 4` wheel sub-steps for rock-solid slope hold.

### 3.4 Steering (`tune.BasicSteering`)

| Field | Default | Meaning |
|---|---|---|
| `maxSteerDeg` | `34` | Maximum center steering lock at low speed (degrees) |
| `ackermannFactor` | `1.0` | `1.0` = full geometric Ackermann (inner wheel turns tighter); `0` = parallel |
| `steerDecaySpeedMs` / `minSteerRatio` | `32` / `0.16` | Reduces max lock smoothly with speed down to `minSteerRatio * maxSteerDeg` |
| `steerRatePerSec` / `returnRatePerSec` | `5.0` / `10.0` | Keyboard turn-in and self-centering speed (`1/s`) |

### 3.5 Powertrain, Gearing, Brakes & Forced Induction (`tune.BasicPowertrain`)

- **Engine torque curve:** Defined by `idleRpm` (`900`), `peakTorqueRpm` (`3500`), `redlineRpm` (`7500`) and `idleTorqueNm` (`260`), `peakTorqueNm` (`460`), `redlineTorqueNm` (`310`). Keep `shiftUpRpm < redlineRpm` (`7000`) and `shiftDownRpm` above `idleRpm` (`3200`).
- **Gearing & drivetrain:** `finalDrive` (`3.621`), `gearRatios` (`{3.927, 2.454, 1.785, 1.413, 1.101, 0.893}` — strictly decreasing), `reverseRatio` (`3.20`), `drivetrainEfficiency` (`0.88`), and `driveBias` (`0.0` = pure RWD, `1.0` = pure FWD, `0.45` = 45/55 AWD).
- **Transmissions:** `TransModes` (`{"Auto", "Semi", "Manual"}`), `shiftDurationSec` (`0.15`), and DCT parameters `dctShiftDurationSec` (`0.05`) / `dctTorqueRetention` (`0.38`).
- **Brakes:** `maxBrakeTorqueNm` (`5800`), `brakeBias` (`0.65` = 65% front; raise if rear locks first under trail-braking), `maxPBrakeTorqueNm` (`3500`), `pBrakeBias` (`0` = rear handbrake).
- **Forced induction (`tune.Simcade.forcedInduction`):** `inductionType` (`"None" | "Turbo" | "Supercharger"`), `maxBoostBar` (`1.1`), `spoolStartRpm` (`2200`), `peakBoostRpm` (`5200`), `spoolUpRate`/`spoolDownRate`, `torqueGainPerBar` (`0.45`), and `superchargerParasiticLoss` (`0.05`).
- **Aerodynamics:** `aeroDragFactor` in `BasicPowertrain` scales simple drag; the full SI `Aerodynamics` module provides `Sedan` (`CdA = 0.66 m²`), `Sports` (`CdA = 0.627 m²`), and `GTTrack` (`CdA = 0.90 m²`, rear-biased downforce + ground-effect stall clamp) presets.

### 3.6 Electronic Assists (`tune.Simcade.assists`)

| Subsystem | Key Fields | Default | Guidance |
|---|---|---|---|
| **ABS** | `absEnabled`, `absSlipThreshold`, `absMinBrakeScale` | `true`, `0.14`, `0.25` | Modulates brake torque when wheel slip drops below `-absSlipThreshold` |
| **TCS** | `tcsEnabled`, `tcsSlipThreshold`, `tcsMinTorqueScale` | `true`, `0.20`, `0.45` | Cuts throttle when driven wheel slip exceeds `tcsSlipThreshold` |
| **ESC** | `escEnabled`, `escMinSpeedMs`, `escUndersteerGradient`, `escYawRateThresholdRadSec`, `escMaxBrakeTorqueNm`, `escThrottleCut` | `true`, `8.0`, `0.0025`, `0.18`, `2600`, `0.55` | Compares measured yaw rate to bicycle-model target and applies single-wheel corrective braking |
| **Launch Control** | `launchControlEnabled`, `launchRpm`, `launchMaxSpeedMs`, `launchTargetSlip` | `true`, `4200`, `12.0`, `0.18` | Holds launch RPM and regulates 1st-gear wheelspin below `launchMaxSpeedMs` |

---

## 4. Troubleshooting Checklist

| Symptom | Likely Cause | Fix |
|---|---|---|
| Car is ignored when sitting in `DriveSeat` | Missing `"Vehicle"` tag, invalid `TuneId`, missing `Body`/`Wheels`, or leftover script inside `Model` | Check Output for `[OpenChassis.VehicleRegistry]` warning and verify zero `LuaSourceContainer`s |
| Car rolls over easily in normal turns | Decorative meshes have mass or `CGHeight` is too high | Set `Massless = true` on all `Visual` parts; lower `CGHeight` so $SSF = t/(2h) \ge 1.3$ |
| Car spins out effortlessly when drifting | Yaw inertia $I_{zz}$ too low (mass concentrated in a tiny center brick) | Increase `WeightBSize` length or place front/rear ballast blocks via `InertiaBallast` |
| Suspension bottoms out at rest | `FrontRestLengthMeters` / `RearRestLengthMeters` shorter than static sag $g/(2\pi f)^2$ | Raise rest length or increase `FrontFrequencyHz` / `RearFrequencyHz` |
| Excessive top speed or sluggish acceleration | `GravComp` mismatched with `Workspace.Gravity`, or drag/gearing uncalibrated | Keep `Workspace.Gravity = 196.2` with `GravComp = 35`; verify top speed with `Aerodynamics.computeTopSpeedMs` |
