# Units & Mathematical Conventions

All internal equations inside `packages/physics` operate strictly in **SI units**. Conversions to and from Roblox world units (`studs`) occur only at the boundary (`packages/core` and `Units.luau`).

## Canonical Conversion
- **`1 meter = 3.5714285714285716 studs`** (`1 stud = 0.28 meters`), matching Roblox's standard metric conversion scale (`STUDS_PER_METER = 1 / 0.28`).

## SI Quantities Used Internally

| Quantity | Unit | Symbol / Notes |
|---|---|---|
| Length / Suspension Travel | meters | `m` |
| Mass | kilograms | `kg` |
| Linear Velocity | meters per second | `m/s` (display conversion: `km/h = m/s * 3.6`) |
| Force (Normal load, Tire, Spring) | Newtons | `N` |
| Torque | Newton-meters | `N·m` |
| Angular Velocity (Wheel `ω`, Engine) | radians per second | `rad/s` (`RPM = rad/s * 60 / (2 * pi)`) |
| Natural Suspension Frequency | Hertz | `Hz` |
| Damping Ratio | dimensionless | `ζ` (`BumpRatio`, `ReboundRatio`) |
| Slip Angle | radians | `rad` |
| Slip Ratio | dimensionless | `κ` |
| Time / Timestep | seconds | `s` |

## Coordinate Conventions (Local Vehicle Space)
- **Forward:** `-Z` (Roblox `CFrame.LookVector`)
- **Right:** `+X` (Roblox `CFrame.RightVector`)
- **Up:** `+Y` (Roblox `CFrame.UpVector`)
- **Positive Steering Angle:** Right turn (`+X` turn) or clearly documented sign per solver module; must remain consistent across Ackermann, slip angle, and visual wheel rotation.
