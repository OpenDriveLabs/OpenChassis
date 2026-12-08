# Spec: Test, Performance & Procedural TestTrack Foundation

- **Phase / Target Version:** `v0.2.0-alpha.1` — Pre-Phase 1 Verification & Perf Foundation
- **Status:** Approved
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Establish the automated test harness, native MicroProfiler + statistical profiler (`Profiler.luau`), procedural SI `TestTrackBuilder`, and Studio `DriveBench` runner before Phase 1 vehicle decoupling begins.

Out of scope: modifying `packages/achassis` scripts, implementing custom vehicle physics (`Phase 2+`), or decoupling the `A-Chassis-1.7.2` model (`v0.2.0`).

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs / `globalTypes.d.luau`:**
  - `debug.profilebegin(label: string)` / `debug.profileend()` — native MicroProfiler markers.
  - `os.clock(): number` — high-resolution monotonic CPU clock in seconds.
  - `gcinfo(): number` — current Luau heap size in KiB.
  - `Stats` (`game:GetService("Stats")`): `PhysicsStepTime: number`, `HeartbeatTime: number`, `FrameTime: number`, `DataSendKbps: number`, `DataReceiveKbps: number`, `ContactsCount: number`, `PrimitivesCount: number`, `MovingPrimitivesCount: number`, `GetTotalMemoryUsageMb(self): number`, `GetMemoryUsageMbForTag(self, tag: EnumDeveloperMemoryTag): number` (`Script`, `PhysicsCollision`, `BaseParts`, `LuaHeap`). Note: `PhysicsStepTimeMs` and `HeartbeatTimeMs` are deprecated and must NOT be used.
  - `StudioTestService` (`game:GetService("StudioTestService")`): `GetTestArgs(self): any`, `EndTest(self, value: any): nil`.
- **Umbilical CLI (`v0.5.0`, `arthurffht/umbilical`):**
  - `umbilical test [PROJECT] --open|--hidden --script FILE --playtest JSON --json` invokes `StudioTestService:ExecutePlayModeAsync(args)` and returns `EndTest(result)` + playtest logs as structured JSON.
- **Units (`packages/physics/src/Units.luau`):**
  - `STUDS_PER_METER = 1 / 0.28` (`1 stud = 0.28 m`).

## 3. Mathematical Model & Exact Formulas (SI)
### 3.1 Nearest-Rank Percentile (`p50`, `p95`, `p99`)
Given $N \ge 1$ sorted duration samples $d_1 \le d_2 \le \dots \le d_N$ (in milliseconds, $\Delta t_{\text{ms}} = (t_{\text{end}} - t_{\text{start}}) \cdot 1000$):
- Rank index for percentile $P \in (0, 100]$:
  $$k = \max\left(1, \min\left(N, \lceil \frac{P}{100} \cdot N \rceil\right)\right)$$
- Percentile value $= d_k$.
- Arithmetic mean $= \frac{1}{N}\sum_{i=1}^{N} d_i$, max $= d_N$.

### 3.2 Production Performance Budgets
- `localFrameP95Ms <= 0.30` ms/frame (`localFrameP99Ms <= 0.60` ms/frame)
- `remoteFrameP95Ms <= 0.05` ms/frame
- `networkKbpsPerVehicle <= 4.0` KB/s (`32.0` Kbps) per active vehicle
- `pureStepP95Ms <= 0.05` ms/step in Lune

### 3.3 Procedural `TestTrack` SI Dimensions (Converted via `Units.metersToStuds`)
- **Main Straightaway:** $1000\text{ m} \times 24\text{ m}$ (`Enum.Material.Asphalt`, `Wetness = 0`), distance posts every $100\text{ m}$.
- **Calibrated Slopes:** $15^\circ$ and $30^\circ$ ramps ($40\text{ m}$ inclined length $\times 14\text{ m}$ wide) with flat entry aprons.
- **Suspension Bump Lanes:** 3 lanes with $0.05\text{ m}$, $0.10\text{ m}$, and $0.20\text{ m}$ height bumps ($0.6\text{ m}$ deep, $6\text{ m}$ wide, $4\text{ m}$ longitudinal spacing).
- **Skidpad:** $120\text{ m} \times 120\text{ m}$ flat asphalt pad with perimeter markers on a $50\text{ m}$ radius circle.
- **Material Strips:** 6 parallel $200\text{ m} \times 10\text{ m}$ lanes: `Asphalt` (`Wetness=0`), `Asphalt` (`Wetness=1`), `Grass` (`Wetness=0.2`), `Ice` (`Wetness=0.5`), `Sand` (`Wetness=0`), `Mud` (`Wetness=0.8`).
- **SpawnPads:** `DefaultPad`, `DropPad` ($+1.0\text{ m}$ height), `Slope15Pad`, `StraightPad`, `BumpPad`, `SkidpadPad`.

## 4. Expected Behavior & Edge Cases
- **Profiler Disabled (`enabled = false`):** `beginScope` / `endScope` return immediately without allocating or calling `os.clock()`.
- **Unclosed / Mismatched `endScope`:** safe guard ignores mismatched calls without crashing or leaving unbalanced stack depth.
- **Zero Samples (`N = 0`):** `summarize` returns `{ count = 0, meanMs = 0, p50Ms = 0, p95Ms = 0, p99Ms = 0, maxMs = 0 }`.
- **Idempotent `TestTrackBuilder.ensureBuilt()`:** if `Workspace.TestTrack` already exists, returns it without duplicating geometry.
- **Normal Play Mode (`GetTestArgs() == nil`):** `DriveBench.tryRun()` exits cleanly without terminating the user's Play session.

## 5. Verification Plan
1. **Static & Lune Unit/Fuzz/Perf Gate:**
   - `stylua --check`, `selene`, `umbilical sourcemap`, `luau-lsp analyze` (`standard` + `roblox` across `packages/physics/src`, `packages/core/src`, `apps/demo-place/src`).
   - `lune run packages/physics/tests/run.luau` (Units round-trips, Version SemVer tests, 1,000-sample deterministic fuzzing with zero `NaN`/`Inf`, 20/60/240 FPS + 150 ms stutter sanity, hot-path `p95 <= 0.05 ms` check).
2. **Automated Studio Test (`umbilical test`):**
   - `umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","ProfilerSanity"]}' --json`
   - Assert exit code `0`, `passed == true`, zero Output errors, and record measured baseline metrics in `docs/benchmarks/baselines.json`.
