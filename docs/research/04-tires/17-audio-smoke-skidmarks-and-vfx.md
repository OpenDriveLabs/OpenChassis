> 📁 Research knowledge base — [index](../README.md) · Tires

# 17. Audio, smoke, *skidmarks*, particles, and sparks

> Mandatory architectural principle (`09-roblox-engine/02-simulation-apis-and-thread-safety.md`): **no audio object, particle emitter, `Beam`/`Trail`, or `Decal` has *Simulation Access***. The physics core only computes scalars and writes attributes; the client reads them in `PreRender` / `PostSimulation`.

## 17.1 Where real tire sound comes from [TEXTBOOK: Sandberg & Ejsmont, *Tyre/Road Noise Reference Book*; Pacejka]
1. **Normal rolling noise** (grows with $V_x$): *air pumping* in the grooves, tread-block impact, and internal toroidal cavity resonance (~200–250 Hz, the "hollow thump" over expansion joints).
2. **High-pitched asphalt *tire squeal* (800–2,500 Hz):** self-excited ***stick-slip*** oscillation of rubber tread blocks in the rear zone of the contact patch when $0.7 \lesssim u \lesssim 2.5$ on dry, smooth pavement. On dirt, gravel, or drenched asphalt there is **no high-pitched *stick-slip*** — instead you hear granular *scrub* or water spray.

## 17.2 Exact physical quantities to drive effects (zero arbitrary "guesses") [physics-based GAME MODEL]
Inside `WheelStep` (`10-luau-architecture/04-reference-code.md`), you already get for free on every step:
- Vector slip velocity: $V_s = \sqrt{V_{sx}^2 + V_{sy}^2}$ (m/s), with $V_{sx} = V_x - \Omega R_e$ and $V_{sy} = V_y$.
- **Mechanical power dissipated as heat/rubber at the contact patch (watts):**
$$P_{\text{slip}} = \lvert F_x V_{sx} + F_y V_{sy}\rvert\ \ [\text{W}]$$
*(Why is $P_{\text{slip}}$ far better than looking only at $\kappa$ or $\alpha$? Because a wheel spinning in mid-air has huge $\kappa$ but $F = 0 \Rightarrow P_{\text{slip}} = 0$, so it never emits smoke in the air; and a car creeping in a parking maneuver has a large $\alpha$ but $V_s \approx 0 \Rightarrow P_{\text{slip}} \approx 0$, so tires never squeal at 2 km/h!)*

| Audiovisual effect | Recommended driving variable | Typical onset → 100% threshold (passenger car, 1 wheel) | Pitch / color / rate tuning |
|---|---|---|---|
| **Tire *squeal* (dry asphalt)** | Saturation $u$ **and** $V_s > 1.5\text{ m/s}$ | $u \in [0.75,\ 1.6]$ | Raise `PlaybackSpeed` slightly (+10–18%) with $V_s$; blend in a low-frequency *scrub* layer when $V_s > 8\text{ m/s}$ (burnout/lock-up) |
| **Black road marks (*skidmarks*)** | $P_{\text{slip}}$ (or $u > 0.85$ with $F_z > 500\text{ N}$) | $3\text{ kW} \to 25\text{ kW}$ | Opacity = `smoothstep(3000, 25000, P_slip)`; width = tire width $b$ (`09`) |
| **Rubber smoke (*tire smoke*)** | Accumulated thermal energy or sustained $P_{\text{slip}}$ | $P_{\text{slip}} > 15\text{ kW}$ for $> 0.25\text{ s}$ (thermal lag!) | In a 1,500 N·m burnout, $F_x \approx 3.3\text{ kN}$ and $V_s \approx 15\text{ m/s} \Rightarrow P_{\text{slip}} \approx \mathbf{50\text{ kW/wheel}}$ (thick smoke!) |
| **Dust / mud / gravel / water spray** | `RaycastResult` material + $\max(\lvert V_x\rvert \cdot 0.2,\ V_s)$ | $V_x > 4\text{ m/s}$ (rolling) or $V_s > 2\text{ m/s}$ (digging) | Initial emitter direction = $-\vec V_{s,\text{world}} + 0.3\hat n$ (throws dirt behind the spinning wheel!) |
| **Metal sparks (*rim sparks*)** | `isFlat` state (`08` §8.4) or *rim strike* ($\delta > 0.85 H_{sw}$) + $\lvert V_{\text{contact}}\rvert > 3\text{ m/s}$ | Immediate on asphalt/concrete/metal | Continuous metallic scraping audio + orange `ParticleEmitter` tangent to velocity |

## 17.3 Thread-safe Simulation → Client bridge in Roblox [ROBLOX-DOC]
To avoid flooding the network with dozens of attributes per wheel:
1. On the server / predicted owner (`StateStore`), you already replicate `Omega`, `DefX`, `DefY`, `Compression` (`10-luau-architecture/01-folder-structure.md`).
2. For **all other clients** (remote non-predicted cars), the local client simply reads the chassis velocity + `Omega`/`Compression` in `PreRender` (or 2 quantized attributes `SlipPowerKw` and `SlipRatioU`) and updates:
   - **Ground marks:** pair of `Attachment`s positioned at `c.point + c.normal * 0.015` feeding one `Trail` per wheel; when the tire drops below the threshold ($P_{\text{slip}} < 3\text{ kW}$) or changes surface material, set `Trail.Enabled = false` (Roblox closes the current segment without deleting earlier segments within `Lifetime` — zero `Instance.new` per frame!).
   - **Modern Roblox audio (`AudioPlayer` → `AudioDeviceOutput` / 3D `AudioEmitter`):** pre-allocate 1 looping *squeal* `AudioPlayer` + 1 *rolling/surface* `AudioPlayer` per wheel (or 1 per axle for distant LOD > 40 m) and modulate only `Volume` and `PlaybackSpeed` with exponential smoothing (`dt * 15`) to avoid audio clicks.
