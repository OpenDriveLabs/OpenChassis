> 📁 Research knowledge base — [index](../README.md) · Tires

# 14. Short-obstacle enveloping and rough roads (MF-Swift / ISO 8608)

> Expands on `08-contact-deformation-damage.md` §8.1–8.2 with geometric road-filtering math from the literature and standardized road profiles for validation.

## 14.1 Obstacle wavelength vs. contact patch length ($2a$) [TEXTBOOK: Pacejka ch. 8–10; Schmeitz, TU Delft thesis 2004]
For a tire with contact patch length $2a \approx 0.14\text{ m}$:
- **Long wavelengths ($\lambda \gg 2a$, e.g., speed bumps, ramps, undulations > 1 m):** a single point/sphere tracking height $z(x)$ and local slope $\beta(x)$ is sufficient.
- **Short wavelengths and steps ($\lambda \lesssim 2a$, e.g., sharp 10 cm curb edge, cobblestone, expansion joint):** the steel belt and sidewall **envelop** the obstacle. A single ray reads a discontinuous step $\Delta z$, producing an unrealistic $F_z$ spike and zero longitudinal impact force; a pure rigid sphere touches the corner earlier, but without locally deforming.

## 14.2 The tandem two-cam filter (*Tandem Elliptical Cams* — MF-Swift) [TEXTBOOK: Schmeitz & Pacejka]
In industry (MF-Swift / ADAMS / Chrono), instead of simulating a finite-element mesh, the real road profile $z(x)$ is replaced by an **effective road plane** defined by effective height $w(x)$ and effective slope $\beta(x)$, swept by two identical elliptical "cams" spaced by $l_s \approx 0.8\cdot(2a)$ (front $x + l_s/2$ and rear $x - l_s/2$):
$$w(x) = \frac{z_c(x + l_s/2) + z_c(x - l_s/2)}{2},\qquad \tan\beta(x) = \frac{z_c(x + l_s/2) - z_c(x - l_s/2)}{l_s}$$
where $z_c$ is the center height of an elliptical cam resting on the actual road profile $z$.
**What this achieves automatically:**
1. When approaching a step of height $h$, the front cam climbs **first**, tilting the effective normal **backward** ($\beta > 0$).
2. The force normal to the effective plane gains a horizontal component $-F_z\sin\beta$ (impact braking against the curb, avoiding the classic *curb-boosting* bug where hitting a curb accelerates the car!) and halves the vertical step until the rear cam climbs up.
3. A gap narrower than the cam is ignored completely ($z_c$ does not fall into it).

## 14.3 Practical, low-cost implementation in Roblox [ROBLOX-DOC / GAME MODEL]
Comparing options inside `BindToSimulation` at 60 Hz (`08` §8.2):
| Method in Roblox | Queries per wheel | Catches upcoming edge? | Horizontal impact force? | Cost and *Thread Safety* |
|---|---|---|---|---|
| **1 `Spherecast` (default from `10-luau-architecture/04-reference-code.md`)** | 1 | ✅ Yes (`result.Normal` already tilts back and up on the edge!) | ✅ Yes, via `c.normal * fz` | Low; **Safe** (`BindToSimulationParallel` ok) |
| **Tandem of 2 small `Spherecast`s** | 2 ($r_c \approx 0.35 R_0$ at $\pm 0.4 a$) | ✅ Yes, and filters steps better without "lifting too early" | ✅ Yes, normal of the segment between the 2 contacts | Medium (8 casts/car); **Safe** |
| **3–5 radial fan `Raycast`s** (`-45°..+45°`, with `RaycastParams.Margin`) | 3–5 | ✅ Yes, can drive per-sector deformation on *bones* (`08` §8.5) | ✅ Yes, vector sum of compressed fibers | Medium; `Raycast` is **Safe** (`Margin` added in 2026 **[ROBLOX-DOC]**) |

**Recommended scaling (physics LOD) [GAME MODEL]:**
- Use **1 `Spherecast`** as the universal default (already returns the tilted `Normal` on a curb and the velocity of moving platforms).
- If you want local visual tire wrapping over a rock/curb at near-standstill, run the **3–5 extra short rays only on the client in `PreRender`** for cars `< 25 m` from the camera — zero server cost and zero impact on rollback determinism (`09-roblox-engine/03-networking-authority-and-replication.md`).

## 14.4 Synthetic roads per ISO 8608 (for test rigs) [STANDARD: ISO 8608]
To test *wheel hop*, ride comfort, and contact loss on rough surfaces without modeling thousands of parts, add vertical noise $z_r(s)$ as a function of distance traveled $s$ (m). ISO 8608 classifies road profiles by power spectral density (PSD) at the reference spatial frequency $n_0 = 0.1\text{ cycles/m}$ ($\lambda_0 = 10\text{ m}$), with exponent $w = 2$:
$$G_d(n) = G_d(n_0)\left(\frac{n}{n_0}\right)^{-2}\ \ [\text{m}^3]$$
| ISO 8608 Class | Typical pavement type | Geometric mean $G_d(n_0)$ ($10^{-6}\text{ m}^3$) | Bounds ($10^{-6}\text{ m}^3$) |
|---|---|---|---|
| **A** | New asphalt / smooth race track | **16** | < 32 |
| **B** | Good highway | **64** | 32 – 128 |
| **C** | Average urban street / worn asphalt | **256** | 128 – 512 |
| **D** | Poor pavement / uneven cobblestone | **1,024** | 512 – 2,048 |
| **E** | Rutted/potholed dirt road | **4,096** | 2,048 – 8,192 |

**Fast harmonic synthesis ($N = 16$ summed sinusoids over $s$, deterministic with fixed seed) [TEXTBOOK]:**
$$z_r(s) = \sum_{k=1}^{N} \sqrt{2\,G_d(n_k)\,\Delta n}\;\cos(2\pi n_k s + \varphi_k),\qquad n_k \in [0.05,\ 3.0]\text{ cycles/m}$$
Simply subtract $z_r(s)$ from `c.distance` in `WorldQuery` on materials such as `Cobblestone` or `Ground` to give the suspension live micro-vibration without spending 3D geometry.
