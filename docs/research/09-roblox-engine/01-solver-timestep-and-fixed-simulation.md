> 📁 Research base — [index](../README.md) · Roblox engine
> Verified on 2026-12-18 **[ROBLOX-DOC]**: `RunService`, `StepFrequency`, `Workspace`, *Server authority* page.

# 1. Solver, Timestep, and Fixed Simulation

## 1.1 Engine facts
| Fact | Value |
|---|---|
| Physics solver frequency | **240 Hz** default (~4 *worldsteps* per frame) |
| Adaptive stepping | Islands at 60/120/240 Hz; `PhysicsSteppingMethod` can only be set in Studio |
| Simulation pipeline | **60 Hz** (base) |
| `RunService:BindToSimulation(fn, frequency = Hz60, priority = 2000)` | Runs at a **fixed** step, independent of FPS; requires `Workspace.UseFixedSimulation` |
| `StepFrequency` | `Hz60`, `Hz30`, `Hz15`, `Hz10`, `Hz5`, `Hz1`: **60 Hz is the maximum** |
| Priority | Lower numbers execute first |
| Inside the bound callback | Only properties and methods with **Simulation Access**; anything else throws an **error** |
| Resimulation | With server authority, the client re-runs bound callbacks during rollback |
| Time inside simulation | Use `time()` (synchronized and rewound); `tick()`, `os.time()`, and `os.clock()` are **not** |
| Parallel | `BindToSimulationParallel` (with `Actor`) |

## 1.2 Consequence: the core runs at 60 Hz and substeps internally
At 60 Hz (`dt` = 16.7 ms), three vehicle subsystems sit **at or beyond** the explicit stability limit:

| Subsystem | Natural frequency | Stable explicit step | Solution |
|---|---|---|---|
| Wheel ↔ tire ($\Omega$) | ~19 Hz ([04-tires/02-kinematics-and-slip.md](../04-tires/02-kinematics-and-slip.md) §2.5) | < 16 ms | **4–8 substeps** |
| Tire relaxation | $\tau = \sigma/V$ (30 ms at 72 km/h, 3 ms at 700 km/h) | — | **Implicit Euler** ([04-tires/06-transient-and-low-speed.md](../04-tires/06-transient-and-low-speed.md) §6.3): unconditionally stable |
| Unsprung mass (wheel hop) | ~14 Hz | < 7 ms | Substeps **or** massless wheels |
| Chassis (rigid body) | — | — | **Roblox's solver** integrates at 240 Hz |

**Rule:** the core computes forces **once per 60 Hz step** (with internal substeps for the wheels) and outputs a **constant** net force and torque to the chassis; the solver applies them across the ~4 *worldsteps* of the frame.

## 1.3 One-step delay (unavoidable) and how to live with it
Forces for step *n* use the chassis state from the start of step *n*. For the suspension, that is equivalent to a 16.7 ms delay, so:
- **Excessively high** suspension damping can oscillate: bound $c\,\Delta t/m_{corner} < 1$ (e.g., at 375 kg/corner, $c$ < 22.5 kN·s/m).
- Very stiff springs (> ~200 kN/m per corner on a 1,500 kg car) begin to ring: $\omega\Delta t$ = $\sqrt{200000/375}\cdot 0.0167$ = 0.39, still fine; above ~1 it vibrates **[calculation, explicit stability criterion]**.

## 1.4 Outside server authority (classic model)
Without `UseFixedSimulation`, use `RunService.PreSimulation` / `Stepped` (per frame, variable `dt`). In that case:
- Add a **fixed-timestep accumulator** in code: accumulate frame `dt` and run $N$ steps of 1/60 s (cap at 4 per frame to prevent a spiral of death).
- Results match the `BindToSimulation` version, making later migration straightforward.
