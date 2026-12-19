> 📁 Research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Open-Source Vehicle Physics Projects


Metadata via the GitHub API on 2026-12-18.

| Project | License | ★ | Last push | What to Take From It |
|---|---|---|---|---|
| **Project Chrono** (`projectchrono/chrono`) — UW-Madison / Univ. Parma | BSD-3 | 3.2k | 2026-12-18 | **16 suspension templates** with real hardpoints: DoubleWishbone, DoubleWishboneReduced, MacPhersonStrut, MultiLink, SemiTrailingArm, SolidAxle, SolidThreeLinkAxle, SolidBellcrankThreeLinkAxle, LeafspringAxle, ToeBarLeafspringAxle, SAELeafspringAxle, SAEToeBarLeafspringAxle, ThreeLinkIRS, RigidSuspension, RigidPinnedAxle, GenericWheeledSuspension. **Use it to generate camber(x)/toe(x)/RC(x) tables offline** and import them into Roblox. Docs: https://api.projectchrono.org/wheeled_suspension.html |
| **Jolt Physics** (`jrouwe/JoltPhysics`) | MIT | 13.3k | 2026-12-16 | Spring defined by **frequency + damping** (`ESpringMode::FrequencyAndDamping`, default 1.5 Hz / 0.5), min/max lengths/preload, anti-roll bar in N/m, option to apply force at a fixed point (stable) or at the contact patch (accurate), and `MotorcycleController` with PID lean. **Closest match to what you are building** |
| **NVIDIA PhysX** (`NVIDIA-Omniverse/PhysX`) | BSD-3 | 4.9k | 2026-12-01 | **Sprung-mass** model (`PxVehicleComputeSprungMasses`): distributes body mass across the wheels while preserving the CG. Docs: https://nvidia-omniverse.github.io/PhysX/physx/5.1.0/docs/Vehicles.html |
| **Godot** (`godotengine/godot`) | MIT | 122k | 2026-12-18 | `VehicleWheel3D`: `suspension_stiffness`, `damping_compression`, `damping_relaxation`, `suspension_travel` (simple raycast, derived from Bullet) |
| **Bullet** (`bulletphysics/bullet3`) | zlib (GitHub shows "NOASSERTION") | 15k | 2026-10-09 | `btRaycastVehicle`: the "canonical" game raycast vehicle |
| **Rigs of Rods** (`RigsOfRods/rigs-of-rods`) | GPL-3.0 | 1.3k | 2026-12-15 | Open-source soft-body (spiritual ancestor of BeamNG); suspension docs (coilovers, leaf springs, `shocks2/3`, lift/lowering via `precomp`): https://docs.rigsofrods.org/vehicle-creation/suspension |
| **VDrift** (`VDrift/vdrift`) / **Stunt Rally 3** | GPL-3.0 | 426 / 237 | 2026-12 | Racing simulator with readable suspension and tire dynamics |
| **CARLA** (`carla-simulator/carla`) | MIT | 14.9k | 2026-12-18 | Vehicle physics parameters (Chaos/Unreal) exposed via API |
| **CommonRoad Vehicle Models** (TUM) | see repo | — | — | State-space models: from point-mass up to **multibody with suspension** (Python/MATLAB), with real parameters: https://gitlab.lrz.de/tum-cps/commonroad-vehicle-models |
| **TUMFTM sim_vehicle_dynamics** | LGPL-3.0 | 154 | 2022-06 | Dual-track model from TUM's Roborace team (inactive since 2022) |
| **Modelica Standard Library** | BSD-3 | 641 | 2026-11 | MultiBody library for building suspension mechanisms in OpenModelica |
| **ASAM OpenCRG** | see repo | — | — | Roads with real roughness profiles |
| **MFeval.jl** (`matheusft/MFeval_julia`, port of Marco Furlan's MFeval) | MIT | — | 2026 | MF 5.2 / 6.1 / 6.2 evaluator equivalent to TNO; structure followed in `validation/mf61.js` (`04-tires/18` and `19`) |
| **mf61-tyre-model** (`samvedh4502/mf61-tyre-model`) | MIT | — | 2026 | Cross-validation suite with `sample.tir` and 1,980 points in `mf61_reference.csv` (`validation/validate-mf61.js`) |
| **ExternData** (`beutlich/ExternData`) | BSD-2 | — | 2026 | Modelica library with complete MF 5.2/6.1 `.tir` examples (including pressure and $M_z$) |
| **BicycleParameters** (`moorepants`) | see repo | 43 | 2026-12 | Geometry and inertia of bicycle + rider |
| **TORSION CE** (Unity) | see repo | — | — | Custom educational vehicle physics: https://github.com/LemonMontage420/TORSION-Community-Edition |
| **A-Chassis** (`lisphm/A-Chassis`) — Roblox | MPL-2.0 | 115 | 2026-11-21 | Most widely used chassis on Roblox |
| Roblox raycast (community) | **check each license** | — | — | `Arctxrus/Roblox-Dynamic-Suspension` (dynamic mass), `infantry2kki/Improved-Raycast-Suspension-System`, `Kyariko/KChassis-for-Roblox`, `LeehamsonThe3rd/raycastsuspensionwheel` |

**Licenses (important for a published game):** GPL-3.0 (Rigs of Rods, VDrift) requires distributing derived code under GPL, which is effectively incompatible with a closed-source Roblox game. **Study the code, do not copy it.** MPL-2.0 (A-Chassis) is file-level copyleft. MIT/BSD/zlib (Jolt, PhysX, Chrono, Godot, Bullet) allow porting while keeping the copyright notice.

> ⚠️ **Do not use the leaked GTA V source code (2023)** or anything derived from it: legal risk, risk of getting your Roblox experience banned, and it compromises the credibility of the research.
