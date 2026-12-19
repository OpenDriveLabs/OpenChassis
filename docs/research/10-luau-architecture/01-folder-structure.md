> 📁 Research base — [index](../README.md) · Luau Architecture

# 1. Folder Structure: Where Every Script Lives

> Principle: **pure SI core** (no `game`, no `Instance`, no studs) ← **adapters** (the only layer touching Roblox) ← **orchestrator** (`Simulation`) ← **visuals/audio** (client-only, read-only).

## 1.1 Tree
```
ReplicatedStorage
└─ Vehicle                               (Folder)
   ├─ Core
   │  ├─ Types           (ModuleScript)  exported types for the entire system
   │  ├─ Units           (ModuleScript)  ONLY place with stud/RMU ↔ SI conversions
   │  └─ MathX           (ModuleScript)  smoothstep, lerp, vector clamping
   ├─ Tire
   │  ├─ Brush           (ModuleScript)  combined force (brush model)              → 04-tires/03, 04
   │  ├─ Relaxation      (ModuleScript)  carcass deflection, implicit Euler         → 04-tires/06
   │  └─ Surfaces        (ModuleScript)  Enum.Material → μ and Crr multipliers      → 04-tires/07
   ├─ Suspension
   │  └─ Spring          (ModuleScript)  spring + bilinear damper + bump stop       → 03-suspension
   ├─ Steering
   │  └─ Ackermann       (ModuleScript)                                             → 06-steering
   ├─ Powertrain
   │  ├─ Engine          (ModuleScript)  torque curve, engine braking               → 07-powertrain
   │  └─ Differential    (ModuleScript)
   ├─ Aero
   │  └─ Aero            (ModuleScript)                                             → 05-aerodynamics
   ├─ Sim
   │  ├─ WheelStep       (ModuleScript)  1 wheel, substeps (Ω + tire)
   │  └─ VehicleStep     (ModuleScript)  full car: sums forces/torques (SI)
   ├─ Adapters
   │  ├─ ChassisReader   (ModuleScript)  reads CFrame/velocities and converts to SI
   │  ├─ WorldQuery      (ModuleScript)  per-wheel Spherecast → contact in SI
   │  ├─ StateStore      (ModuleScript)  state ↔ attributes (Ω, u, v, gear)
   │  └─ ForceOutput     (ModuleScript)  writes VectorForce/Torque (Rowton)
   ├─ Config
   │  └─ Presets
   │     ├─ Sedan        (ModuleScript)  numbers from 02/04/05 (frozen)
   │     └─ ...
   └─ Simulation         (ModuleScript)  BindToSimulation: the loop
      ├─ ServerLoader    (Script)        RunContext = Server  (see 09-roblox-engine/03 §3.2)
      └─ ClientLoader    (LocalScript or Script with RunContext = Client)

ServerScriptService
└─ VehicleServer
   ├─ Spawner            (Script)        clones the model, marks as predicted, registers
   └─ SeatManager        (ModuleScript)  who is driving → DriverUserId attribute on chassis

StarterPlayer/StarterPlayerScripts
└─ VehicleClient
   ├─ InputSetup         (LocalScript)   creates InputContext/InputActions (Throttle, Brake, Steer, Handbrake)
   ├─ WheelVisuals       (LocalScript)   RenderStepped: positions visual wheels (compression, spin, steer)
   ├─ TireDeformVisual   (ModuleScript)  tire bones driven by attributes            → 04-tires/08 §8.5
   ├─ VehicleAudio       (LocalScript)   rpm/slip → sounds (outside simulation)
   └─ VehicleCamera      (LocalScript)

Workspace (car model)
Car (Model, tag "Vehicle")
├─ Body (Part, PrimaryPart, root)  + VectorForce "Drive" + Torque "Drive" + Attachment "COM"
├─ Ballast_* (Parts)               → 02-mass-weight-inertia/04 §4.3
├─ Wheel_FL / FR / RL / RR (Attachment on Body, at the suspension mount point)
│     attributes: Omega, DefX, DefY, Compression, SpinAngle (visual)
└─ Visual (Model, Massless)
```

## 1.2 Dependency Rules (Preventing Spaghetti)
| Layer | May depend on | Must **not** depend on |
|---|---|---|
| `Core` | nothing | everything else |
| `Tire`, `Suspension`, `Steering`, `Powertrain`, `Aero` | `Core` | `Adapters`, `game`, other sibling leaves (except `Tire/*` with each other) |
| `Sim` | `Core` + physics modules | `Adapters`, `game` |
| `Adapters` | `Core` + Roblox APIs | physics modules |
| `Simulation` | `Sim` + `Adapters` + `Config` | visuals, audio |
| Visual client | `Core/Units`, attributes | writing simulation state |

**Why:** every module in `Core`, physics, and `Sim` runs **outside Roblox** (tests in a standard Luau runtime) and is deterministic. That is what makes prediction/rollback reliable (`09-roblox-engine/03` §3.3).

## 1.3 Module Size
- Target: **≤ 150 lines** per ModuleScript; single responsibility.
- Hot functions (per wheel, per substep) **do not allocate tables**: they take and return numbers (multiple returns).
- Mutable state lives only in pre-allocated state tables (`WheelState`), copied to/from attributes **once per step**.
