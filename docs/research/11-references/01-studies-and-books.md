> 📁 Research base — back to [index](../README.md). Badge legend: [methodology](../00-methodology/confidence-badges-and-method.md).

# Public Studies, Textbooks, and Standards


### 7.1 Engineering Textbooks (Primary Sources for Formulas)
- Gillespie, T. D. — *Fundamentals of Vehicle Dynamics* (SAE): quarter-car, roll, load transfer.
- Milliken, W. F. & Milliken, D. L. — *Race Car Vehicle Dynamics* (SAE): geometry, anti-dive/squat, RC, FVSA.
- Dixon, J. C. — *Suspension Geometry and Computation* (Wiley): kinematics of all types.
- Reimpell, J., Stoll, H., Betzler, J. — *The Automotive Chassis*: catalog of production axle types.
- Pacejka, H. B. & Besselink, I. J. M. — *Tire and Vehicle Dynamics* (3rd ed., Butterworth-Heinemann, 2012): primary tire reference (MF 5.2 / 6.1, brush model, relaxation, tandem cams, motorcycles).
- Wong, J. Y. — *Theory of Ground Vehicles* (Wiley): surface friction, soil mechanics (Bekker), off-road mobility.
- Sandberg, U. & Ejsmont, J. A. — *Tyre/Road Noise Reference Book*: rolling acoustics and *stick-slip*.
- Foale, T. — *Motorcycle Handling and Chassis Design*; Cossalter, V. — *Motorcycle Dynamics*.
- Rill, G. — *Road Vehicle Dynamics*: TMeasy tire model (used in Chrono).

### 7.2 Papers with DOI / Public Access
| Reference | Why It Matters |
|---|---|
| Besselink, Schmeitz & Pacejka (2010), *An improved Magic Formula/Swift tyre model that can handle inflation pressure changes*, Vehicle System Dynamics 48 (Suppl. 1): 337–352 — https://doi.org/10.1080/00423111003748088 | MF 6.1 pressure equations (`PFZ1`, `PPX*`, `PPY*`, `PPZ*`, see `04-tires/19`) |
| Rhyne, T. B. & Cron, S. M. (2006), *Development of a Non-Pneumatic Wheel*, Tire Science and Technology 34(3): 150–169 | Non-pneumatic tire physics (*Tweel* / shear beam, `04-tires/10`) |
| Karnopp, Crosby, Harwood (1974), *Vibration Control Using Semi-Active Force Generators*, J. Eng. Ind. — https://doi.org/10.1115/1.3438373 | Origin of skyhook damping |
| Sharp, R. S. & Crolla, D. A. (1987), *Road vehicle suspension system design — a review*, Vehicle System Dynamics 16(3):167–192 | Classic review of suspension design |
| *Survey on Some Automotive Semi-Active Suspension Control Methods: A Comparative Study on a Single-Corner Model* (IFAC 2011) — https://skoge.folk.ntnu.no/prost/proceedings/ifac11-proceedings/data/html/papers/0446.pdf | Semi-active control laws compared on a quarter-car model |
| SAE 940863, *Development of the Semi-Active Suspension System Based on the Sky-Hook Damper Theory* — https://doi.org/10.4271/940863 | Industrial application |
| *Use of generated artificial road profiles in road roughness evaluation* (J. Mod. Transport.) — https://link.springer.com/content/pdf/10.1007/s40534-017-0122-1.pdf | Generating road profiles per **ISO 8608** (classes A–H) |
| *The vibrations induced by surface irregularities in road pavements* (Eur. Transp. Res. Rev.) — https://link.springer.com/content/pdf/10.1007/s12544-013-0127-8.pdf | ISO 8608 class table + quarter-car |
| *Road vehicle suspension design, dynamics and control* (perspectives editorial, Vehicle System Dynamics; accepted version at Lancaster) — https://eprints.lancs.ac.uk/id/eprint/50045/1/VSD_Road_Vehicle_Suspension_Design_Dynamics_and_Control_Accepted.pdf | Overview: passive → semi-active → active |

### 7.3 Standards and Open Data
- **ISO 8608**: PSD-based road roughness classification, classes A (very good) through H (very poor). Use it to generate coherent road noise (`04-tires/14`).
- **ISO 4000-1 / ETRTO**: metric tire dimensions, load indices (`LI`), speed symbols (`SS`), and high-speed *de-rating* (`04-tires/09`).
- **Regulation (EU) 2020/740 (Annex I)**: rolling-resistance classes A–E ($C_{rr}$ in N/kN) for C1/C2/C3 tires (`04-tires/07`).
- **49 CFR § 575.104 (NHTSA UTQG)**: wet-traction thresholds (`AA/A/B/C`) on asphalt and concrete, *treadwear*, and temperature ratings (`04-tires/09`).
- **ASAM OpenCRG**: open road-surface format for tire/vibration simulation; free download; repository https://github.com/asam-ev/OpenCRG ; website http://www.opencrg.org
- **Firestone Airide manuals** (air springs: effective area, volume, frequency).
- **OptimumG Tech Tips** (frequency, damping, roll gradient), Section 4.3.

### 7.4 Vehicle Physics in Games (Public Talks and Articles)
- Jared Cone (Psyonix), *It IS Rocket Science! The Physics of Rocket League*, GDC 2018 — slides: https://media.gdcvault.com/gdc2018/presentations/Cone_Jared_It_Is_Rocket.pdf
- Toyful Games, *Making Custom Car Physics in Unity (for Very Very Valet)*: raycast with 3 forces per tire — https://youtu.be/CdPYlj5uZeI
- Marco Monster, *Car Physics for Games* (2003, classic): https://www.asawicki.info/Mirror/Car%20Physics%20for%20Games/Car%20Physics%20for%20Games.html
- Vehicle Physics Pro documentation (Edy), open markdown on GitHub: https://github.com/EdyJ/vehicle-physics-docs
- BeamNG JBeam (public documentation; the engine is not open-source): reference values for `beamSpring`/`beamDamp` — suspension springs ~40,000, damper values ~4,500, links/arms ~8,000,000 — and *torsionbars* for anti-roll bars: https://documentation.beamng.com/modding/vehicle/sections

### 7.5 Academic Studies Using GTA
These exist, but they focus **on computer vision and autonomous-vehicle testing, not suspension physics**: *Beyond Traditional Simulators: Adopting Videogames for AV Testing* (HAL/IEEE: https://hal.science/hal-04242049v1/document ) and *Beyond Grand Theft Auto V for Training, Testing...* (arXiv:1712.01397). **No public study measuring the suspension dynamics of GTA V or GTA 6 was found.** Section 10 proposes how to perform that measurement yourself.
