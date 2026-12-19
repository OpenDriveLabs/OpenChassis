> 📁 Research base — [index](../README.md) · Audits

# Audit — Round 2 (Tires, Aero, Mass, Roblox, Code)

## 1. What the Original Document Gets Right (Confirmed in This Round)
| Claim in Original | Where | Verification |
|---|---|---|
| Gravity 196.2 stud/s² ≈ 54.9 m/s²; real = 35.04 stud/s² | Part I, l. ~70 | ✅ Matches the official units table (`00-methodology/units-and-conventions.md`) |
| Compensating gravity with a chassis force to keep default avatars | Part I, l. ~74 | ✅ Matches option C in this base; formula verified (`02-mass-weight-inertia/04` §4.5) |
| Drag ½ρC_dAv² with ρ = 1.225 | Part II, l. ~939 | ✅ Correct formula (`05-aerodynamics/01`) |
| `fDownForceModifier` as a handling field | Initial table | ✅ Real GTA V `handling.meta` field [RAGE DATA] |
| Visual tire deformation using bones, not per-frame EditableMesh | Part II | ✅ Same conclusion (`04-tires/08` §8.5) |

## 2. What Needs Caveats or Updates
| Claim in Original | Issue | Correction in This Base |
|---|---|---|
| Main loop in `RunService.PreSimulation` | Valid in the classic model, but under **server authority** the docs require `BindToSimulation` (fixed 60 Hz, only APIs with simulation access) | `09-roblox-engine/01` and `03`; code in `10-luau-architecture/04` |
| "NextGenerationReplication raises physics replication from 15 Hz to 60 Hz" | **[UNVERIFIED]**: the docs consulted list NextGenerationReplication as a prerequisite for server authority, but the "15 → 60 Hz" rate was not found | Do not use the number without a source |
| Downforce applied as a single force at the CG (code example) | Loses per-axle aerodynamic balance | `05-aerodynamics/01` §1.2 and `03` §3.3: force per axle |
| Power law $F_z^{0,85}$ as the sole load sensitivity (Part IX, error 5) | Valid model, but without measured data; MF has real data | `04-tires/05` §5.1: MF linear + power law at extreme loads |
| No substeps for the wheel | Testing in this round showed instability with 1 substep | `10-luau-architecture/05` §5.1: minimum 4 |

## 3. Errors Found in MY Drafts During This Round (Fixed)
| Error | How It Was Found | Fix |
|---|---|---|
| Claimed `GetVelocityAtPosition` lacked simulation access | Re-reading the API page | It has simulation access and is Safe (`04-tires/02` §2.1 corrected) |
| Combined-slip table had approximate values | Recomputed by script | Exact values in `04-tires/04` §4.5 |
| Low-speed damping could exceed μF_z | JS simulation (−11,870 N spike) | Total-force clamp in `WheelStep` |
