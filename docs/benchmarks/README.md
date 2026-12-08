# Performance Benchmarks & Telemetry

OpenChassis enforces quantitative performance and stability gates at both the pure-Luau level (Lune) and the live engine level (Roblox Studio via Umbilical).

## Performance Budgets

| Scope | Metric | Budget |
|---|---|---|
| `LocalVehicleStep` | `p95` frame cost | `<= 0.30 ms` |
| `LocalVehicleStep` | `p99` frame cost | `<= 0.60 ms` |
| `RemoteVehicleStep` | `p95` frame cost | `<= 0.05 ms` |
| Active Vehicle Replication | Outbound/Inbound rate | `<= 4.0 KB/s` (`32 Kbps`) |
| `PureStep` (Lune hot path) | `p95` step cost | `<= 0.05 ms` |

## 4-Layer Verification Workflow

1. **Lune Pure Physics, Fuzz & GC Harness:**
   ```powershell
   lune run packages/physics/tests/run.luau
   ```
2. **Automated Studio DriveBench (Hidden or Open Studio via Umbilical):**
   ```powershell
   umbilical test apps/demo-place/default.project.json --hidden --script apps/demo-place/tests/edit_check.luau --playtest "{\"bench\":\"DriveBench\",\"scenarios\":[\"BaselineTrackCheck\",\"BaselineCarHealth\",\"ProfilerSanity\"]}" --json
   ```
3. **Interactive Studio Drive Test (Studio MCP + `umbilical serve`):**
   - Verify acceleration, steering, braking, and zero Output errors (`umbilical logs --level error,warning`).
4. **Native MicroProfiler (`Ctrl+F6`):**
   - Enable `Profiler.setMicroProfilerEnabled(true)` to emit `OpenChassis:<scope>` bars directly inside Roblox Studio's MicroProfiler and HTML dumps.

See [baselines.json](./baselines.json) for recorded historical baselines across releases.
