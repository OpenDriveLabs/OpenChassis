> 📁 Research base — [index](../README.md) · Tires

# 9. Sizes, Official Markings (ISO/ETRTO, UTQG), and Derived Geometry

## 9.1 How to Read a Metric Tire Code [STANDARD: ISO 4000-1 / ETRTO]
Sidewall example: **`245/40 R18 97Y XL`**
| Field | Example Value | Physical Meaning | Unit |
|---|---|---|---|
| Nominal section width ($b_{mm}$) | `245` | Unloaded section width on the measuring rim | mm |
| Series / aspect ratio ($AR$) | `40` | Sidewall height as % of width ($H_{sw}/b$) | % |
| Construction | `R` | Radial (`D` or `-` = bias-ply; `B` = bias-belted; `ZR` = radial > 240 km/h) | — |
| Rim diameter ($D_{aro,in}$) | `18` | Diameter at the bead seat (1 in = 25.4 mm) | in |
| Load index ($LI$) | `97` | Maximum rated load per tire (**730 kg** = 7,161 N) | — |
| Speed symbol ($SS$) | `Y` | Maximum rated speed (**300 km/h**) | — |
| Reinforcement | `XL` / *Extra Load* | Reinforced carcass rated for higher nominal pressure (e.g., 290 kPa vs. 250 kPa for SL) | — |

**Imperial *flotation* notation** (common on off-road pickups and monster trucks, e.g., `35×12.50 R17`): the first number is already the **overall outer diameter** in inches ($D_0 = 35\text{ in} = 0.889\text{ m}$), the second is the width ($b = 12.5\text{ in} = 0.3175\text{ m}$), and the third is the rim diameter **[STANDARD: TRA / ETRTO]**.

## 9.2 Exact Geometric Equations from the Size Code [TEXTBOOK / CALCULATION]
Converting to SI ($b = b_{mm}/1000$ in m, $AR$ in %, $D_{aro,in}$ in inches):
$$H_{sw} = b\cdot\frac{AR}{100}\ \ [\text{m}],\qquad R_{aro} = \frac{D_{aro,in}\cdot 0.0254}{2}\ \ [\text{m}],\qquad R_0 = R_{aro} + H_{sw}\ \ [\text{m}]$$
$$C_0 = 2\pi R_0\ \ [\text{m}],\qquad V_{ar} \approx 2\pi\left(R_{aro} + \tfrac{1}{2}H_{sw}\right)\cdot\left(k_{sec}\,b\,H_{sw}\right)\ \ [\text{m}^3]$$
where $k_{sec} \approx 0.78\text{–}0.82$ accounts for rubber wall thickness and rounding of the toroidal air cavity **[geometric INFERENCE]**.

**Calculated examples [CALCULATION]:**
| Size | Typical Application | $b$ (m) | $H_{sw}$ (mm) | $R_{aro}$ (m) | Nominal $R_0$ (m) | Circumf. $C_0$ (m) | Est. Volume $V_{ar}$ (L) |
|---|---|---|---|---|---|---|---|
| `205/55 R16` | Compact sedan | 0.205 | 112.8 | 0.2032 | 0.3160 | 1.985 | ~30.2 |
| `245/40 R18` | Sport sedan | 0.245 | 98.0 | 0.2286 | 0.3266 | 2.052 | ~33.5 |
| `245/30 R20` | Supercar (low profile) | 0.245 | 73.5 | 0.2540 | 0.3275 | 2.058 | ~26.3 |
| `315/70 R17` | Off-road pickup (~35") | 0.315 | 220.5 | 0.2159 | 0.4364 | 2.742 | ~113.9 |

> ⚠️ **Nominal ETRTO vs. measured `.tir` file:** ETRTO permits manufacturing tolerance and crown growth (~2–4% in section height). In Chrono's `Sedan_Pac02Tire.tir` (labeled 245/40 R18 in examples), `UNLOADED_RADIUS = 0.344 m` (closer to a `245/45 R18`, whose nominal radius is $0.3389\text{ m}$). When a measured `.tir` is available, **always use the file's `UNLOADED_RADIUS`**; use the ETRTO formula only when generating procedural presets from the size string.

## 9.3 Load Index (`LI`) and Speed Symbol (`SS`) Table [STANDARD: ISO 4000-1 / ETRTO]
| LI | Max Load (kg / N) | LI | Max Load (kg / N) | Symbol | Max Speed (km/h) | Symbol | Max Speed (km/h) |
|---|---|---|---|---|---|---|---|
| **84** | 500 kg / 4,905 N | **95** | 690 kg / 6,769 N | **Q** | 160 | **V** | 240 |
| **88** | 560 kg / 5,494 N | **97** | 730 kg / 7,161 N | **R / S** | 170 / 180 | **W** | 270 |
| **91** | 615 kg / 6,033 N | **100** | 800 kg / 7,848 N | **T / H** | 190 / 210 | **Y** | 300 |
| **93** | 650 kg / 6,377 N | **104** | 900 kg / 8,829 N | **(Y)** | > 300 | | |

**High-speed load-capacity *de-rating* (ISO 4000-1 / ETRTO) [STANDARD]:**
- **V** rating (240 km/h): 100% up to 210 km/h → drops linearly 3% per 10 km/h down to **91%** at 240 km/h.
- **W** rating (270 km/h): 100% up to 240 km/h → drops 5% per 10 km/h down to **85%** at 270 km/h.
- **Y** rating (300 km/h): 100% up to 270 km/h → drops 5% per 10 km/h down to **85%** at 300 km/h.
*(Physical reason: hysteresis heating grows with flexing frequency $\Omega$, potentially causing tread separation if max load and max speed coincide—a direct physical basis for overloaded highway blowouts.)*

## 9.4 US UTQG Grading [STANDARD: NHTSA, 49 CFR § 575.104]
1. **Treadwear** (e.g., `100`, `200`, `400`, `600`): comparative wear index against a Course Monitoring Tire over a 7,200-mile course. Street semi-slicks sit at `140–200`; touring tires at `400–700`. It is **not** a direct formula for $\mu$, but correlates inversely with compound softness ([`05`](05-load-pressure-camber-temperature.md) §5.6).
2. **Traction** (`AA`, `A`, `B`, `C`): **locked-wheel wet** friction coefficient $\mu$ at 40 mph (64.4 km/h) on two official test surfaces:
   - **AA:** $\mu > 0.54$ (asphalt) **and** $> 0.38$ (concrete).
   - **A:** $\mu > 0.47$ (asphalt) **and** $> 0.35$ (concrete).
   - **B:** $\mu > 0.38$ (asphalt) **and** $> 0.26$ (concrete); **C:** below B.
3. **Temperature** (`A`, `B`, `C`): resistance to heat buildup on a lab test drum — **A** (> 115 mph / 185 km/h), **B** (100–115 mph), **C** (85–100 mph, legal minimum).

## 9.5 Compact Luau Parser for Metric Sizes [GAME MODEL]
```lua
--!strict
-- Extracts b, Hsw, and R0 (in meters) from strings such as "245/40 R18"
local function parseMetricSize(spec: string): (number, number, number)
	local wStr, arStr, rimStr = string.match(spec, "(%d+)%s*/%s*(%d+)%s*[A-Za-z]+%s*(%d+%.?%d*)")
	assert(wStr and arStr and rimStr, "Invalid format: use e.g. '245/40 R18'")
	local b = (tonumber(wStr) :: number) * 0.001
	local hsw = b * ((tonumber(arStr) :: number) * 0.01)
	local rRim = ((tonumber(rimStr) :: number) * 0.0254) * 0.5
	return b, hsw, rRim + hsw
end
```
To estimate **only an initial guess** for $C_z$ when no `.tir` is available: for gauge pressure $p$ (Pa), $C_z$ grows nearly linearly with $p\sqrt{b\cdot 2R_0}$ (empirical Rhyne/SAE formula; order of magnitude 200–320 kN/m for passenger tires at 220 kPa) **[TEXTBOOK, approximation — prefer measured values]**.
