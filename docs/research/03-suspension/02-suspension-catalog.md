> 📁 Part of the research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Suspension — Complete Catalog of Types

Format for each entry: **how it works → where it appears (real world / GTA 6 archetype) → dynamic signature → how to simulate in a raycast model → open-source template.**

### A. Dependent (Solid Axle: Both Wheels on the Axle Are Linked)
Common signature: **camber relative to the ground stays nearly constant** (the axle tilts with the surface), high unsprung mass (skitters over bumps), one wheel disturbs the other, excellent off-road articulation.

**A1. Leaf-spring solid axle (Hotchkiss)**
- *How it works:* semi-elliptic leaf springs act simultaneously as both spring and axle locator. Inter-leaf rubber/friction provides Coulomb damping.
- *Where:* pickups, vans, trucks, classic muscle cars, and utility vehicles. In GTA 6: stock '95 Bison 900, vans, and work trucks **[INFERENCE from real-world counterparts]**.
- *Signature:* **axle wrap/wind-up** (drive torque rotates the axle and bends the leaf into an "S", inducing launch *wheel hop*), roll steer, internal friction (hysteresis).
- *Simulation:* axle as a 2-DOF body (bounce + roll) with its own mass; springs mounted **at spring spacing $s$, not track width $t$** → $K_\phi = k\,s^2/2$, softer in roll than an independent setup. Add a small smoothed Coulomb friction force.
- *Open-source:* Chrono `LeafspringAxle`, `SAELeafspringAxle` (SAE 6-rigid-body model with longitudinal force *tie-up*), `ToeBarLeafspringAxle`.

**A2. Four-link solid axle + coil or air springs**
- *Where:* muscle cars (triangulated 4-link), Jeeps and off-roaders, air-ride trucks. **Monster trucks: "four-link racing suspension... nitrogen-charged shocks that offer 30 inches of travel"** (≈76 cm) — official Monster Jam: https://monsterjam.com/en-us/monster-jam-101
- *Signature:* link-geometry-tunable anti-squat; very long travel.
- *Simulation:* same as A1, but with "perfect" location (no wind-up) and anti-squat per Section 4.5. For monster trucks: ~0.76 m travel, very soft springs, and **multiple dampers per wheel** (total force = sum).
- *Open-source:* Chrono `SolidAxle` (4-link-guided axle).

**A3. Three-link solid axle + Panhard rod or Watt's link**
- *How it works:* two lower longitudinal arms + one upper link; lateral location comes from a Panhard rod (diagonal bar) or Watt's link (3-bar mechanism).
- *Signature:* with a **Panhard rod, the axle shifts laterally over travel** (the bar swings through an arc); with a Watt's link, almost zero shift. Roll center sits at the Panhard rod height (midline) or the Watt's pivot.
- *Simulation:* lateral axle offset $\Delta y \approx L_p(1-\cos\beta)$ with $\beta$ = bar angle; rear RC = bar height.
- *Open-source:* Chrono `SolidThreeLinkAxle`, `SolidBellcrankThreeLinkAxle` (MAN trucks).

**A4. Torque tube / ladder bars**: solid axle reacting torque through a long tube or ladder frame to the chassis. Drag cars and vintage vehicles. Signature: high, fixed anti-squat.

**A5. De Dion**: rigid tube connects the wheels (constant camber), while the differential mounts to the chassis (lower unsprung mass). Signature: solid-axle behavior with reduced *wheel hop*.

**A6. Twin I-Beam / Twin Traction Beam (Ford)**: two crossing beams, each pivoting from the opposite side of the frame. Technically independent, but camber varies sharply with travel. Older Ford pickups.

**A7. Unsprung / centrally pivoted axle (walking beam)**
- *Where:* tractors, harvesters, and go-karts (on a kart, chassis flex serves as the suspension). In GTA: lawn mowers and tractors **[INFERENCE]**.
- *Simulation:* wheels rigidly attached to the chassis (tire acts as sole spring), or an axle on a central pivot that rolls freely.
- *Open-source:* Chrono `RigidSuspension`, `RigidPinnedAxle`.

### B. Semi-Dependent

**B1. Twist-beam (*torsion beam*)**
- *How it works:* two trailing arms joined by a U- or V-section crossbeam that **twists**. The beam acts as a built-in anti-roll bar.
- *Where:* rear of most FWD compacts, hatchbacks, and entry-level minivans. In GTA 6: compacts/hatches and the "understeering FWD minivan" noted by The Drive **[INFERENCE]**.
- *Signature:* camber behavior halfway between solid and independent, roll limited by beam twist, cheap and compact.
- *Simulation:* two independent wheels + a high anti-roll bar term ($k_{arb}$ = beam torsional stiffness / $t^2$) + slight camber coupling.
- *RAGE note:* `MF_AXLE_R_TORSION` likely denotes this (or a torsion-bar spring). **Ambiguous**.

### C. Independent (Each Wheel Has Its Own Linkage)

**C1. MacPherson strut**
- *How it works:* the spring-damper unit doubles as the upper steering pivot; there is only a single lower control arm.
- *Where:* front of most passenger cars. The Porsche 718 (inspiration for the Pfister Growler) uses MacPherson struts **at all four corners** **[TEXTBOOK/manufacturer]**.
- *Signature:* modest camber gain that degrades at large travel; **low roll center that drops rapidly when lowered** (over-lowering a MacPherson setup can push the RC below ground, increasing roll rather than reducing it). Strut stiction under lateral load.
- *Simulation:* travel-indexed camber lookup derived from geometry. **Height-dependent RC** (`rc = rc0 + g_rc·Δheight`, with $g_{rc} > 1$) so the Lowered Kit reproduces the real effect.
- *Open-source:* Chrono `MacPhersonStrut`.

**C2. Double wishbone / SLA (*short-long arm*)**
- *How it works:* upper arm shorter than lower arm → the knuckle tilts inward under compression → negative camber gain.
- *Where:* sports cars, pickups (IFS front), HMMWV, formula cars.
- *Signature:* fine control over camber curve, RC, and anti-dive by the designer.
- *Simulation:* camber(x) from FVSA (Section 4.5); toe(x) for bump steer.
- *Open-source:* Chrono `DoubleWishbone` and `DoubleWishboneReduced` (massless arms).

**C3. Pushrod / pullrod**: double wishbone with chassis-mounted spring actuated via a rod and *rocker* bellcrank. Formula cars and hypercars. Signature: tunable (including progressive) *motion ratio* and lower unsprung mass.

**C4. Multi-link (4–5 arms)**
- *How it works:* decouples longitudinal compliance (bump comfort) from lateral precision, with controlled toe behavior.
- *Where:* rear of modern sedans, GTs, and sports cars.
- *Signature:* **toe-in under bump/lateral load** at the rear, stabilizing high-speed cornering.
- *Simulation:* camber(x) + toe(x) + toe(F_y) (*compliance steer*).
- *Open-source:* Chrono `MultiLink`.

**C5. Trailing arm and semi-trailing arm**
- *Trailing:* arm pivots about a transverse axis; zero camber change relative to the body (ground camber tracks body roll 1:1). VW Beetle front, dune buggies.
- *Semi-trailing:* angled pivot axis. Both camber **and toe** vary with travel: under hard roll and *lift-off*, the tail steps out. Classic BMWs (E30) and early Porsche 911s.
- *Simulation:* toe(x) and camber(x) coupled via the pivot angle.
- *Open-source:* Chrono `SemiTrailingArm`.

**C6. Swing axle**: each half-shaft pivots near the differential. **Jacking**: in hard cornering the rear lifts and the outside wheel goes into positive camber → sudden oversteer/rollover. VW Beetle (rear), Corvair. Great for a "dangerous classic car" in-game.

**C7. Long-travel off-road (trophy truck / buggy / UTV)**
- Front double A-arm with extended arms; rear 4-link or trailing arm; **position-sensitive bypass dampers** (stiffer near end of travel).
- UTVs like Polaris RZR: **Three-link IRS**. Open-source: Chrono `ThreeLinkIRS`.
- *Simulation:* 0.4–0.6 m travel **[order of magnitude]**, position-dependent damping $c(x)$, and hydraulic bump stop.

**C8. ATV (quad bike)**: front double A-arm; rear rigid swingarm (sport) or IRS (utility). RAGE uses `HF_ENABLE_LEAN` to inhibit mid-air roll.

### D. Elastic Medium (What Acts as the Spring)

| Type | How it works | Force vs. travel curve | Simulation |
|---|---|---|---|
| **Coil spring** | Steel rod in helical torsion | Linear (or progressive via variable pitch) | $F = kx$ (+ progressive term) |
| **Leaf spring** | Steel blades in bending | Nearly linear + **Coulomb friction** | $F = kx + F_c\,\text{sign}(v)$ smoothed |
| **Torsion bar** | Longitudinal or transverse bar twisted by an arm | Linear | Same as coil; ride height set by clocking the anchor |
| **Air spring (bellows)** | Compressed gas inside a rubber bag | **Progressive; stiffness ∝ pressure** | See formula below |
| **Hydropneumatic (Citroën)** | Nitrogen in a sphere separated by a diaphragm from load-bearing oil | Progressive (gas law); self-leveling height | Same as air spring + leveling loop |
| **Rubber / Hydrolastic / Hydragas (Mini, BMC)** | Rubber cones; fluid-linked front-to-rear | Strongly progressive; reduces pitch | Progressive spring + pitch coupling |
| **Bump stop / helper spring** | Polyurethane stop near end of travel | Steeply progressive | $F_{bs} = k_{bs}\max(0, x - x_{bs})^n$, n ≈ 2–3 |

**Air spring (applies to air ride, trucks, and the game's "Air Bag Suspension"):** Firestone *Engineering Manual*:
$$F = p_g\,A_e,\qquad k \approx \frac{n\,(p_g + p_{atm})\,A_e^2}{V} + p_g\frac{dA_e}{dx},\qquad f = \frac{1}{2\pi}\sqrt{\frac{k\,g}{F}}$$
$n$ = polytropic exponent (1.0 isothermal, slow; 1.4 adiabatic, fast). **Consequence:** **raising pressure to lift the car stiffens the spring**, and "airing out" when parked softens it. Sources: Firestone manual (e.g., https://mrostop.com/uploads/firestone_pdfs/W01-358-9601.pdf ) and summary at https://mechwiki.com/en/components/parts/air-spring

### E. Damping (What Separates a "Boat" from a Race Car)

| Type | Operation | Signature | Simulation |
|---|---|---|---|
| **Twin-tube / monotube (passive)** | Oil forced through shim stacks; monotube adds pressurized gas | **Digressive** curve: firm at low shaft speed, softer at high speed | 4-way: low/high speed × bump/rebound with "knee" |
| **Adjustable (clickers)** | Tunable valves | Player can "tune" it | Scalars on $c$ |
| **Bypass / position-sensitive** | External tube ports: soft mid-stroke, firm near ends | Off-road, trophy trucks | $c(x)$ |
| **Semi-active valved (CDC)** | Solenoid continuously adjusts valve opening | Comfort + control | $c(t)$ via control law (skyhook) |
| **Magnetorheological (MagneRide)** | Iron-particle fluid; magnetic field changes viscosity. Developed by Delphi for GM | Sensors sample **1,000×/s**; gen 4.0 reacts **45% faster** | $c(t)$ with near-instantaneous response |

Sources: https://en.wikipedia.org/wiki/Active_suspension ; https://hagerty.com/media/news/gms-magneride-4-0-debuts-with-45-quicker-reflexes

**Skyhook law (semi-active):** Karnopp, Crosby & Harwood, 1974, *Vibration Control Using Semi-Active Force Generators*, J. Eng. Ind., DOI https://doi.org/10.1115/1.3438373. Two-state version (IFAC 2011 survey: https://skoge.folk.ntnu.no/prost/proceedings/ifac11-proceedings/data/html/papers/0446.pdf ):
$$c = \begin{cases} c_{max} & \text{if } \dot z_s(\dot z_s - \dot z_u) > 0\\ c_{min} & \text{otherwise}\end{cases}$$

### F. Active and Interconnected Suspensions

| System | How it works | Source |
|---|---|---|
| **Mercedes ABC / Magic Body Control** | Hydraulic actuators in series with springs; **stereo camera scans the road ~15 m ahead** (Road Surface Scan) and pre-acts the suspension; *Curve* mode tilts the car into corners | https://mercedes-benz.com/en/mercedes-benz/innovation/magic-body-control ; https://mercedesblog.com/magic-body-control-curve-tilting-function |
| **Citroën Hydractive** | Hydropneumatic system with extra spheres switched by solenoid valves (soft/firm modes) and self-leveling ride height | http://citroenet.org.uk/miscellaneous/hydraulics/hydraulics-1.html |
| **Toyota/Lexus KDSS** | Anti-roll bars with hydraulically interconnected cylinders: locked in corners (up to −50% peak roll); off-road they **free up articulation**. Fully mechanical, invented by Kinetic Pty (Australia) | https://en.wikipedia.org/wiki/Kinetic_Dynamic_Suspension_System ; https://www.lexomans.com/manguide-58.html |
| **Full active hydraulic (1980s–90s F1, Lotus/Williams)** | Actuators replace springs; controller commands ride height directly | Wikipedia *Active suspension* |
| **Electromagnetic (Bose)** | Linear electric motors as actuators | Wikipedia *Active suspension* |
| **Electronic sway-bar disconnect (Jeep etc.)** | Switch disconnects the anti-roll bar for off-road articulation | **[TEXTBOOK]** |

**Simulation:** an ideal actuator is a force $F_{act}$ added to the spring. "Curve tilting" applies a force that **reverses** the roll moment. KDSS sets $k_{arb}$ high on pavement and ≈0 off-road (switched by speed or travel differential).

### G. Car-Culture Suspensions (What Gives a GTA-Style Game Identity)

**G1. Lowrider hydraulics (hydros):** Speedhunters, *The Science of Hitting Switches* (2018): https://www.speedhunters.com/2018/07/the-science-of-hitting-switches/ ; BendACorner *Hydraulics 101*: https://bendacorner.com/article-hydraulics-101
- *Hardware:* **stock springs and shocks are replaced by hydraulic cylinders**. **Pumps** (electric motor + gear head + reservoir) force fluid in; **"dump" valves** release fluid and the corner drops; cockpit **switch box** (one switch per corner/axle); **battery bank** powers the motors.
- *Physics:* fluid is incompressible, so the cylinder only extends when the pump runs and only retracts when the dump valve opens. The "hop" comes from **timing pulses** in phase with body oscillation — resonance, like pushing a swing **[physical INFERENCE]**.
- *In RAGE:* `FLAG_HAS_LOWRIDER_HYDRAULICS` (can hop) vs. `..._DONK_HYDRAULICS` (no hop, tilt/shift only).
- *Simulation:* each corner becomes a **position actuator** with target height, max flow rate (pump-limited extend speed), dump valve (fast drop), and **no spring of its own** (or a very stiff rubber/tire spring). Hopping emerges naturally when pulsing at maximum compression.

**G2. Air ride / "bagged" / stance:** air bags + compressor + tank + valve manifold + height sensors. Signature: adjustable ride height on the fly, pressure-dependent spring stiffness (formula in D), and "airing out" (laying frame when parked). In GTA 6: Air Bag Suspension and Stance kits.

**G3. Lifted:** *suspension lift* (longer springs/arms altering geometry) vs. *body lift* (spacers between body and frame without altering geometry). Physical effect: **higher CG → greater load transfer and easier rollovers**; better approach and departure angles. Matches the "asphalt −0.4" trade-off of the Raised Kit in GTA 6.

**G4. Slammed / static drop:** lowered coilovers; little residual bump travel (rides on bump stops), negative camber, lower RC (see C1). Matches the Lowered Kit.

**G5. Donk / hi-riser:** classic American cars on oversized wheels and lifted suspension; RAGE has a dedicated "donk" hydraulic flag. Physics: very high CG + huge unsprung mass (26–30" wheels) **[INFERENCE]**.

### H. Two-Wheelers (Motorcycles, Dirt Bikes, Bicycles)

| Front | How it works | Signature |
|---|---|---|
| **Conventional telescopic fork** | Sliding tubes with internal springs and oil | **Heavy brake dive** (no anti-dive) |
| **Inverted fork (USD)** | Stouter outer tubes on top; higher bending stiffness | Precision; standard on sportbikes and motocross |
| **BMW Telelever** | Fork only steers; longitudinal A-arm + monoshock handle suspension | Anti-dive |
| **BMW Duolever / Hossack / Fior** | Twin wishbones decouple steering from suspension | High anti-dive, no sliding tubes. Source: https://bmwmotorcycles.com/en/engineering/detail/suspension/duolever.html |
| **Earles / leading link, girder, springer** | Swing arms or parallelograms (vintage and custom bikes) | Period-correct "classic" feel |

| Rear | Signature |
|---|---|
| **Twin-shock swingarm** | Classic/custom |
| **Monoshock with rising-rate linkage (Pro-Link, Uni-Trak)** | Progressive rate with travel; standard on dirt bikes |
| **Single-sided swingarm** | Visual styling; identical physics |

- **In a game, motorcycle suspension matters less than lean control.** RAGE uses rider CG shifting + target angle (`fMaxBankAngle`, `fWheelieBalancePoint`). Jolt Physics (MIT) implements a `MotorcycleController` with a **PID-style lean spring** and speed-based steering limit so the bike stays upright (see Section 8).
- **Bicycles (BMX/MTB in GTA):** Whipple model / Meijaard et al. benchmark; open-source implementation in `moorepants/BicycleParameters`.

### I. Other Vehicles Present in GTA 6

| Vehicle | Real-world suspension | Simulation |
|---|---|---|
| **Heavy trucks / buses** | Air springs with leveling valves; tandem *walking beam* or leaf | Air spring + tandem axle coupling |
| **Trailers** | Leaf spring, or rubber torsion axle (e.g., Dexter Torflex) | Spring + internal rubber damping |
| **Tracked vehicles** | Torsion bars per road wheel; Christie, Horstmann, hydropneumatic | RAGE models tracks as extra wheels (`MF_HAS_TRACKS`) |
| **Aircraft (landing gear)** | **Oleo-pneumatic strut (*oleo strut*)**: gas spring + oil orifice | Air spring + quadratic $v^2$ damping |
| **Boats / airboats** | No suspension: hull + buoyancy | RAGE uses `CBoatHandlingData` with buoyancy sample points |
