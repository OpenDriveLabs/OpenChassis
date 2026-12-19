> 📁 Research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Audit of the Original Document — Suspension and Sources (Round 1)


| # | Excerpt from Your Document | Status | Correction |
|---|---|---|---|
| 1 | Ben Lyons, "Technical Director of Physics", Nürburgring 2022, 2006 BMW 325i E90, V4 class | ✅ Confirmed | — |
| 2 | "123 laps", "68th overall" | ⚠️ 123 laps appears in secondary sources; 68th not verified | Mark as secondary source |
| 3 | "Lyons returned in 2023 and competed in NLS in 2024" | ❓ Unverified | Remove or find a primary source |
| 4 | "Expanded its automotive division with sim-racing specialists" | ⚠️ Only **Lewis Bentley** is confirmed (credits) | Cite Bentley only |
| 5 | Rob Nelson: GTA IV weight + GTA V accessibility; control over drivetrain, tires, suspension, and steering | ✅ Confirmed (Dazed) | — |
| 6 | Stephen Donkin: "everything speaks to everything else" + examples of springs compressing when someone gets in, hydroplaning, *tire flex*, arms bending | ❌ **Real quote, wrong context.** Donkin spoke about interconnected systems (police, bugs) to TechRadar; **the vehicle examples are not his** | Separate the quote from the examples; mark the examples as [UNVERIFIED] |
| 7 | "Digital Foundry highlighted that Rockstar does not use node-beam soft-body" | ❌ DF said "realistic panel deformation that directly alters handling dynamics". It did not describe the architecture | Quote the actual phrase; the rest is [INFERENCE] |
| 8 | Bibliography: video `YqrA_VDfVgQ` labeled as "Digital Foundry Tech Review" | ❌ That is a third-party video ("GTA 6 Crash Physics Are Real, but Are They Soft-Body?") | Actual DF review: https://www.digitalfoundry.net/reviews/grand-theft-auto-6-a-landmark-achievement-that-redefines-a-console-generation and https://www.youtube.com/watch?v=qsBU0bcpONA |
| 9 | Table 1.3 of `handling.meta` | ⚠️ Missing **all suspension parameters** | Add the table from Section 3.1 |
| 10 | `vecInertiaMultiplier`: X = pitch, Y = roll, Z = yaw | ✅ Consistent with RAGE axes (X right, Y forward, Z up) | — |
| 11 | "In real cars (and in GTA 6) the damper never has the same value in compression and rebound" | ⚠️ Confirmed in **RAGE/GTA V** (CompDamp ≠ ReboundDamp); GTA 6 is not public | Replace "GTA 6" with "RAGE (GTA V)" |
| 12 | Frequencies: modern street 1.4–1.8 Hz; supercars 2.0–3.0 Hz | ⚠️ Above OptimumG (passenger cars 0.5–1.5 Hz) | See Section 4.3 |
| 13 | $k = m_c(2\pi f)^2$ with $m_c$ = total corner mass | ⚠️ Conceptually imprecise | Use **sprung** mass and rate **at the wheel** (Section 4.2) |
| 14 | Example calculations (33,309.9 N/m; 7,068.6 N·s/m; 110.4 mm) | ✅ Arithmetic checked | — |
| 15 | Camber curves $\gamma = \gamma_0 - 1{,}8x + 14x^2$ (MacPherson) and $-6{,}5x$ (double wishbone) | ❌ **No source.** From FVSA, −6.5°/m yields ~0.16°/25 mm, low for a sports-car double wishbone | Generate tables from geometry (Chrono) or from $1/l_{FVSA}$ |
| 16 | "4 real suspension types" | ⚠️ Incomplete | See Section 5 (25+ types) |
| 17 | Vertical tire stiffness 187,894–320,967 N/m | ✅ Plausible (cited study), typical range for a passenger tire | Keep with reference |
| 18 | "Muscle cars twist the chassis when accelerating just like in the GTA 6 trailers" | ❓ Unverified | Mark as [UNVERIFIED] or remove "in GTA 6" |
| 19 | Load transfer (2,152.1 N per axle at 0.9 g) | ✅ Checked: $1500\cdot0{,}9\cdot9{,}81\cdot0{,}52/1{,}6/2$ | — |
| 20 | Chrono "implements 15 suspension types" | ⚠️ Current documentation lists **16 templates** (including generic) | Update |
| 21 | "Lewis Bentley, GT World Series 2018 world finalist" | ✅ Sources state he qualified for the 2018 world final | — |



## Gaps From This Round
- **GTA 6 internals** (geometry types per car, tire model, solver): not public. No official source describes them.
- **Lowrider hydraulics in GTA 6:** 2 guides claim it ("Slammed Lowrider Suspension" with bounce/tilt), but no official video was found. Status: **probable**.
- **Suspension fields in GTADB for GTA 6:** unverified (Cloudflare block).
- **Exact semantics of `MF_AXLE_*_TORSION`:** community documentation does not describe the effect.
- Ranges marked as "order of magnitude" (motion ratio, off-road and dirt-bike travel, damper knee) are typical textbook values, not measurements.
- The Luau code in Section 6 is pure math and **has not been executed in Roblox Studio**.
