# Spec: Phase 1 — Clean Car via Umbilical (`VehicleRegistry`, Typed `Tune`, Decoupled Init & Drive)

- **Phase / Target Version:** `v0.2.0` — Phase 1: Clean Car via Umbilical (`Issues #6–#9`)
- **Status:** Verified
- **Owner:** OpenDriveLabs

## 1. Goal & Scope
Decouple the baseline A-Chassis `1.7.2` car kit out of the vehicle `Model` into centralized, strictly typed (`--!strict`) micro-modules (`<= 300 lines` each) in `packages/core` and `packages/physics`:
- Discover vehicles via `CollectionService` tag `"Vehicle"` and string attribute `"TuneId"` (`VehicleRegistry`).
- Migrate the A-Chassis `1.7.2` configuration table into a typed `--!strict` `Tune` registry under `ReplicatedStorage/OpenChassis/Core/Shared/Tunes/`.
- Migrate `Initialize`, `MiscWeld`, and `Units` into centralized server modules (`ChassisInitializer`, `WheelRigBuilder`, `WeldUtils`) and `packages/physics/src/Units.luau`.
- Migrate `Drive.luau` into flat, Data-Oriented Design (DOD) client runtime modules (`DriveSession`, `InputController`, `SteeringController`, `TransmissionController`, `PowertrainController`) with zero legacy `NumberValue` trees or yielding inside `RunService.PreSimulation`.
- Strip all scripts out of `apps/demo-place/assets/A-Chassis.1.7.2.rbxm` to produce a zero-script `apps/demo-place/assets/DemoCar.rbxmx` tagged `"Vehicle"` with `TuneId = "Default"` (stripping RobloxScript-only `SourceAssetId` so Umbilical sync applies cleanly).

**Out of scope for Phase 1:**
- Custom Shapecast / impulse suspension (`Phase 2`, `v0.3.0`).
- Custom Pacejka tire model & wheel rotational inertia solver (`Phase 3–4`).
- Multiplayer snapshot buffer replication (`Phase 5`).
- Native IAS, Audio API, and `PluginContext` SDK migrations for legacy A-Chassis plugins (`Phase 6`).

## 2. References & Sources (No Coding From Memory)
- **Official Roblox Creator Docs & `globalTypes.d.luau`:**
  - `CollectionService`: `GetTagged(tag)`, `GetInstanceAddedSignal(tag)`, `GetInstanceRemovedSignal(tag)`, `HasTag(instance, tag)`.
  - `BasePart`: `SetNetworkOwner(player?)`, `AssemblyLinearVelocity`, `AssemblyAngularVelocity`, `CustomPhysicalProperties`, `Massless`.
  - `RunService.PreSimulation:Connect(fn: (dtSim: number) -> ())`.
  - `UserInputService`: `InputBegan`, `InputChanged`, `InputEnded`, `LastInputTypeChanged`, `GetLastInputType()`, `GetFocusedTextBox()`.
  - Constraints: `WeldConstraint`, `SpringConstraint`, `HingeConstraint` (`ActuatorType = Motor`, `LimitsEnabled`, `MotorMaxTorque`, `AngularVelocity`, `CurrentAngle`), `AlignOrientation` (`Mode`, `AlignType`, `RigidityEnabled`, `ReactionTorqueEnabled`), `BodyGyro` (`P`, `D`, `MaxTorque`, `CFrame`), `VectorForce` (`RelativeTo = World`, `ApplyAtCenterOfMass`).
  - Time & Math: `os.clock()` (monotonic CPU seconds; `tick()` is deprecated).
- **Upstream A-Chassis `1.7.2` (`packages/achassis/Scripts/`):**
  - `Units.luau` (lines 1–37): Roblox unit conversion scale (`1 stud = 280 mm = 0.28 m`, `1 RMU = 21.952 kg`).
  - `A-Chassis Tune.luau` (lines 1–462): complete baseline parameter schema and defaults.
  - `Initialize.luau` (lines 1–804): wheel mass/alignment, `Arm`/`Base`/`Axle`/`AxleP`, `SuspensionGeometry` vs legacy wishbone fallback, `Steer`, `Rotate`, `#AV`/`#BV` motor hinges, `#Weight` brick & `CGHeight`, `#GRAVCOMP`, `Flip`, seat occupant masslessness, `SeatWeld` network ownership & exit brake.
  - `MiscWeld.luau` (lines 1–74): `MakeWeld` / `ModelWeld` helpers and `SeatWeld.C0` driver seating offset.
  - `Drive.luau` (lines 1–1571): input handling, throttle/brake smoothing, Ackermann & speed-decay steering + counter-steer + 4WS, automatic/semi/manual shifting, CVT/clutch/torque converter, Detomiks NA/Electric/Turbo/Supercharger torque curve, incline comp, ABS/TCS/ESC/LSD, fixed `1/60 s` `PreSimulation` loop, and 8 Hz `Auto` / `Flip` loop.
  - `apps/demo-place/assets/A-Chassis.1.7.2.rbxm`: inspected via `@lune/roblox` — contains `DriveSeat` (`VehicleSeat`), `Body` (`Model` with `Aerodynamics`, `Sounds`), `Wheels` (`FL`, `FR`, `RL`, `RR` each with `SuspensionGeometry`, `Parts`, `WheelFixed`, `SuspensionFixed`), `Misc`, and `A-Chassis Tune` (which is stripped in `DemoCar.rbxm`).

## 3. Mathematical Model & Exact Formulas (SI & Roblox Boundary Conversions)
### 3.1 Unit Conversions (`packages/physics/src/Units.luau`)
Given Roblox standard metric scale:
- $\text{METERS\_PER\_STUD} = 0.28\text{ m/stud}$, $\text{STUDS\_PER\_METER} = 1 / 0.28 \approx 3.57142857\text{ studs/m}$.
- $\text{KG\_PER\_RMU} = 21.952\text{ kg/RMU}$, $\text{RMU\_PER\_KG} = 1 / 21.952\text{ RMU/kg}$.
- $\text{GRAVITY\_EARTH\_MS2} = 9.80665\text{ m/s}^2$, $\text{LBFT\_TO\_NM} = 1.356\text{ N}\cdot\text{m/lb-ft}$.
- Force conversion: $\text{FORCE\_N\_TO\_ROBLOX} = \text{RMU\_PER\_KG} \cdot \text{STUDS\_PER\_METER}$.
- Spring stiffness / damping conversion: $\text{STIFFNESS\_NM\_TO\_ROBLOX} = \text{RMU\_PER\_KG}$, $\text{DAMPING\_NSM\_TO\_ROBLOX} = \text{RMU\_PER\_KG}$.
  - Upstream `kgf/mm` to Roblox stiffness: $k_{\text{rbx}} = k_{\text{kgf/mm}} \cdot 9806.65 \cdot \text{RMU\_PER\_KG}$.
  - Upstream `10^3 kg/s` to Roblox damping: $c_{\text{rbx}} = c_{\text{k-kg/s}} \cdot 1000 \cdot \text{RMU\_PER\_KG}$.
- Torque conversion: $\text{TORQUE\_NM\_TO\_ROBLOX} = \text{FORCE\_N\_TO\_ROBLOX} \cdot \text{STUDS\_PER\_METER}$.

### 3.2 Wheel Density & `#Weight` Ballast (`ChassisInitializer` / `WheelRigBuilder`)
- Wheel cylinder volume in studs³: $V_{\text{wheel}} = \pi \cdot (S_y / 2)^2 \cdot S_x$, density $\rho_{\text{wheel}} = (m_{\text{wheel,kg}} \cdot \text{RMU\_PER\_KG}) / V_{\text{wheel}}$.
- Remaining chassis target mass in RMU: $\Delta m_{\text{rbx}} = m_{\text{total,kg}} \cdot \text{RMU\_PER\_KG} - m_{\text{current,rbx}}$.
- Weight brick size in studs: $S_{\text{wb}} = (W_{\text{mm}}, H_{\text{mm}}, L_{\text{mm}}) / 280$, density $\rho_{\text{wb}} = \operatorname{clamp}(\Delta m_{\text{rbx}} / (S_{\text{wb},x} S_{\text{wb},y} S_{\text{wb},z}), 0.01, 100)$.

### 3.3 Detomiks Torque Curve & Fixed-Timestep Loop (`PowertrainController`)
- Blending curve helper:
  $$f(m, n, p, q, M, b, x) = \operatorname{clamp}\left(M - \left(\frac{q - n}{b^p - b^m}(b^x - b^m) + n\right),\, 0,\, M\right)$$
- Fixed simulation step: $\Delta t_{\text{sim}} = 1/60\text{ s}$ with accumulator clamped to `maxFrameDt = 0.15 s` and `maxSubstepsPerFrame = 4` (`deltaTime = dt * 60 = 1.0`).
- DCT shift duration (`ShiftUpTime`, `ShiftDnTime`) and `"Rev"` RPM-match shifting run via non-yielding state (`shiftTimer`, `shiftDirection`) updated inside the simulation step instead of `task.wait()` inside `PreSimulation`.

## 4. Expected Behavior & Edge Cases
- **Vehicle Rig Contract:**
  - Root `Model` MUST have `CollectionService` tag `"Vehicle"` and string attribute `"TuneId"` resolving to an entry in `Tunes`.
  - Required children: `DriveSeat` (`VehicleSeat`), `Body` (`Model`), `Wheels` (`Model` with `FL`/`FR`/`RL`/`RR` or `F`/`R` `BasePart`s). Optional: `Misc` (`Model`).
  - Zero `LuaSourceContainer` (`Script`, `LocalScript`, `ModuleScript`) descendants inside the vehicle `Model`.
- **0 km/h / Rest State & Division Guards:**
  - Guard `x = math.max(rpm / 1000, 0.001)` in horsepower calculation `TotalTorque * x / 5.252` and HPLimit `HPLimit * (5.252 / x)`.
  - Guard `OppositeWheel` angular speed (`math.max(oppRotSpeed, 0.001)`) in LSD differential calculations.
  - Guard `_CurrentRatio * fFDr == 0` -> `_spLimit = 0`.
  - Apply `ExitBrake` on `#BV` and zero `#AV` when driver leaves seat or `DriveSession.destroy()` runs.
- **Default Shifting Usability:**
  - `Tunes.Default` preserves baseline A-Chassis 1.7.2 vehicle dynamics parameters while setting `LoadDelay = 0` (since `VehicleRegistry` manages lifecycle cleanly) and `AutoShiftVers = "Old"` so pressing `W` immediately shifts into 1st gear and pressing `S` at low speed shifts into Reverse. (`"New"` mode remains fully implemented and selectable per Tune.)
- **Invalid / Missing Configs or Attributes:**
  - Missing `TuneId`, unknown `TuneId`, or missing `DriveSeat`/`Body`/`Wheels` logs a descriptive `warn(...)` and skips registration cleanly without crashing the server or client loop.
- **Idempotency & Cleanup:**
  - `ChassisInitializer` sets attribute `OpenChassisInitialized = true` to avoid double-building constraints if re-observed; cleanup disconnects all `RBXScriptConnection`s on vehicle removal.
  - Client waits up to 5 seconds for `OpenChassisInitialized == true` before creating `DriveSession` if the player sits immediately on spawn, and cleans up deterministically on unseat, death, vehicle removal, or `Client.stop()`.

## 5. Verification Plan
1. **Static & Lune Unit Tests:**
   - Run `.\scripts\check.ps1`: `stylua --check`, `selene`, `umbilical sourcemap`, `luau-lsp analyze` (`standard` + `roblox`), and `lune run packages/physics/tests/run.luau` (including new `Units` RMU, force, torque, stiffness, damping tests).
   - Verify all `.luau` files under `packages/physics/src`, `packages/core/src`, `apps/demo-place/src` are `<= 300 lines`.
2. **Automated Studio Test (`umbilical test`):**
   - `umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest '{"bench":"DriveBench","scenarios":["BaselineTrackCheck","BaselineCarHealth","Phase1CleanCarCheck","ProfilerSanity"]}' --json`
   - Assert `DemoCar` has `"Vehicle"` tag, `TuneId = "Default"`, zero scripts, `OpenChassisInitialized == true`, `#Weight`, and `#AV`/`#BV` wheel motors.
3. **Mandatory Roblox Studio Drive Test (Umbilical + Studio MCP):**
   - Sync via `umbilical serve apps/demo-place/default.project.json` + `umbilical status --wait`.
   - Enter Play mode (`start_stop_play`), seat the local player in `Workspace.Vehicles.DemoCar.DriveSeat`.
   - Drive using `user_keyboard_input`: accelerate (`W`), steer left (`A`), steer right (`D`), brake/reverse (`S`).
   - Verify zero errors/warnings in `get_console_output` and `umbilical logs --level error,warning`, verify live telemetry (`speedMs`, `engineRpm`, `gear`, `steerAngleRad`) via `execute_luau`, capture `screen_capture`, and stop Play mode.
