> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# GTA 6 — Suspension and Systems Encountered by the Player

### 2.1 Upgrades and Systems (Player Guides, Nov–Dec 2026)

| System in GTA 6 | What it does in-game | Evidence | Real-world equivalent |
|---|---|---|---|
| **Lowered Suspension Kit** | Lowers the car. On the Ganado: **asphalt +0.3, off-road −0.3** (stat bars) | **[GUIDE]** ×3: gtabay.com, heistatlas.com, gta6supercars.com | Lowering springs / dropped coilovers |
| **Raised Suspension Kit** | Lifts the car. On the Ganado: **off-road +0.2, asphalt −0.4** | **[GUIDE]** ×3 (same) | Suspension lift kit |
| **Stance kits (Dropped Stance / Cambered Stance)** | Under *Pro Builds → Wheel Kits* at Vice Auto Customs; enable air-ride height adjustment | **[GUIDE]**: thegameswiki.com and videos | Air ride + negative camber ("stance") |
| **Air Bag Suspension** | Factory-fitted on some cars (Vicky's Dominator, '85 Sentinel); **raises while driving, lowers when parked**; adjusted via the vehicle options menu (hold D-pad left, tap up) | **[GUIDE]** ×4 (2026 videos, mmoexp) | Height-controlled air suspension |
| **Slammed Lowrider Suspension** | Lowers the car and unlocks hydraulic **bounce and tilt** controls ('77 Albany Manana) | **[GUIDE]** ×2: gta6.house, beebom.com. ⚠️ Pre-release articles called this "unconfirmed" | Lowrider hydraulics (pumps, cylinders, "dump" valves) |
| **Off-road lift kits** | Wasteland Off-Road (Port Gellhorn): raised suspension and deeper-lug tires, boosting the off-road rating for Thrillbilly Mud Club events | **[GUIDE]** ×3 | Suspension lift + M/T tires |
| **Monster trucks** | '95 Bravado Bison 900 Monster (based on 2nd-gen Dodge Ram), Vapid Marshall | **[GUIDE]**: gtabase, damnmodz | 4-link + nitrogen-charged shocks (see index) |
| **Light off-road** | Dominator Buggy, Sandking XL/XT, Verus (ATV), side-by-sides | **[GUIDE]**: gtaclub.app | Long-travel, double A-arm, 3-link IRS |
| **Motorcycles** | Wheelies/stoppies controlled via rider body lean; front-end dive under braking | **[GUIDE]** + trailers | Telescopic fork + monoshock swingarm |
| **Damage** | Deformation alters handling; a shot-out tire drops the car onto the rim and can cause a rollover | **[PRESS]** DF + **[GUIDE]** | Misalignment, bare rim on pavement |

> 💡 **Design takeaway [INFERENCE]:** GTA 6 exposes suspension to the player as a **trade-off between two stats** (asphalt vs. off-road) and as **car-culture expression** (stance, air, lowrider, lifted). For your game, this suggests two layers: (a) real underlying physics; (b) named presets players immediately understand ("Lowered", "Raised", "Air Ride", "Hydraulics").

### 2.2 GTA 6 Internal Data (Lead Pending Confirmation)
GTADB publishes a *"Detailed Configuration — configured physics properties"* section for GTA 6 vehicles with fields such as *Centre-of-Mass Offset (Native XYZ)*, *Inertia Multiplier (Native XYZ)*, *ABS Strength*, *Brake Bias*, *Braking Force*, and *Drive Distribution* (example: https://gtadb.net/gta-6/vehicles/bison ). **The names match those of GTA V's `handling.meta`**, suggesting that the data schema descends from RAGE **[INFERENCE]**. Automated retrieval cannot confirm whether suspension fields are present because the site blocks automated access (Cloudflare). **Action item:** open a GTA 6 vehicle page on GTADB in a browser and check whether fields like *Suspension Force* and *Roll Centre* appear. If they do, you will have actual per-vehicle game values.
