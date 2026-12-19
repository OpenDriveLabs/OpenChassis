> 📁 Research base — [index](../README.md)

# Methodology, Confidence Badges, and Research Base Rules

## Purpose of This Research Base
This research base serves as a technical reference for building GTA 6-grade vehicle physics in Roblox — capturing its **weight and driving character** across tires, suspension, mass, aerodynamics, powertrain, brakes, and steering — inside a modular Luau architecture. Each file covers **a single topic** and can be read standalone.

## Confidence Badges (Mandatory on Every Substantive Claim)
| Badge | Meaning | Safe to implement directly? |
|---|---|---|
| **[OFFICIAL]** | Developer (Rockstar, Roblox) or official documentation | Yes |
| **[ROBLOX-DOC]** | Official Roblox Creator Hub documentation, verified on the stated date | Yes (APIs change: re-verify) |
| **[PRESS]** | Specialist press (Digital Foundry, The Drive, TechRadar) | As behavioral reference |
| **[RAGE-DATA]** | GTA V / RDR2 modding documentation (predecessor to GTA 6) | As design inspiration |
| **[GUIDE]** | Player guides and videos (2+ agreeing = likely) | As behavioral reference |
| **[TEXTBOOK]** | Established engineering literature (Pacejka, Milliken, Gillespie, Rill, Wong, Hucho) | Yes |
| **[STANDARD]** | Standard or regulation (ISO, EU, SAE) | Yes |
| **[INFERENCE]** | Conclusion drawn by this research without a direct source stating it | Only after testing |
| **[GAME-MODEL]** | Deliberate simplification for gameplay/performance, not physical reality | Yes, knowing it is an approximation |
| **[UNVERIFIED]** | No source found | **No** |

*(In audit/calculation tables, the compact status labels **[VERIFIED]**, **[CALCULATION]**, **[ESTIMATE]**, and **[UNVERIFIED]** are also used when classifying individual numbers or formulas.)*

## Rules
1. **No unitless formulas.** Every equation declares the unit of each symbol.
2. **"Typical" numbers require a range and a source.** If a value is an estimate, mark it **[INFERENCE]** or **[ESTIMATE]**.
3. **Nothing about GTA 6 without a source.** The game's internals are not public (see `01-gta6-reference/`).
4. **Roblox APIs change.** Every file in `09-roblox-engine/` carries its verification date (2026-12-18).
5. **Code in this base is reference material, not tested production code.** Each code block states whether it has been executed. As of now, **none** has been executed in Roblox Studio.

## Writing Conventions
- Standard English numeric formatting (decimal point `.` and thousands comma `,`) in both prose and code.
- Physical variables in italics/LaTeX; API identifiers in `code`.
- Sign conventions follow `00-methodology/units-and-conventions.md` (axes and slip convention).

## Most Frequently Used Primary Sources
- Roblox Creator Hub (`.md` docs: `https://create.roblox.com/docs/...md`)
- GTAMods Wiki (`handling.meta`, `vehicles.meta`)
- Pacejka, *Tire and Vehicle Dynamics*; Rill, *Road Vehicle Dynamics*; Milliken, *Race Car Vehicle Dynamics*; Gillespie, *Fundamentals of Vehicle Dynamics*; Wong, *Theory of Ground Vehicles*; Hucho, *Aerodynamics of Road Vehicles*
