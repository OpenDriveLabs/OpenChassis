# Deformable 245/40 R18 Street Tire Asset Guide

This guide documents the production **245/40 R18 everyday dirty street tire** SkinnedMesh asset (`.glb`) and PBR texture set built for OpenChassis's client-side `TireDeformRig.luau` visual deformation pipeline.

> **100% Roblox TOS Compliant:** All sidewall markings use strictly generic ISO 4000-1 / ETRTO / NHTSA UTQG codes (`245/40 R18 97W`, `RADIAL TUBELESS`, `TREADWEAR 400 TRACTION A TEMPERATURE A`, `DOT 4026`, `MAX LOAD 730 KG (1609 LBS) MAX PRESS 340 KPA`, `OUTSIDE` / `INSIDE`). Zero third-party brand names, zero trademarked logos, and zero URLs/links appear anywhere in the mesh or textures.

---

## 1. Asset Files & Reproducible Generator

| Artifact | Repository Path | Details |
|---|---|---|
| SkinnedMesh `.glb` | `apps/demo-place/assets/tires/OpenChassis_245_40_R18_Deformable.glb` | glTF 2.0 binary, **2,496 triangles**, **1,403 vertices**, **38 bones**, embedded PBR PNGs (`baseColor`, `normal`, packed `ORM`) |
| Albedo PBR map | `apps/demo-place/assets/tires/textures/tire_albedo.png` | `1024×1024` sRGB PNG — photorealistic weathered charcoal rubber, scuffed tread blocks, dusty groove silt, road-grime outer sidewall & brake-dust inner sidewall with full mipmap edge-bleed dilation (`0` `#000000` seam pixels) |
| Normal PBR map | `apps/demo-place/assets/tires/textures/tire_normal.png` | `1024×1024` **OpenGL Y+** PNG — 3×3 Scharr tangent-space normals: 5-rib street tread, 4 circumferential rain channels with TWI bars, micro-sipes, radial serrations, sculpted shoulder buttress lugs & embossed ISO lettering |
| Roughness PBR map | `apps/demo-place/assets/tires/textures/tire_roughness.png` | `1024×1024` linear PNG — `[0.502, 0.957]` (clean satin sidewall `0.52–0.65`, worn tread `0.58–0.74`, dusty grooves/curb scuffs `0.78–0.96`) |
| Metalness PBR map | `apps/demo-place/assets/tires/textures/tire_metalness.png` | `1024×1024` linear PNG — `0.000` dielectric rubber across all pixels |
| Generator script | `tools/tire-generator/GenerateDeformableTire.ps1` | Deterministic Windows PowerShell + .NET C# generator supporting master PBR baking (`-PbrSourceDir`) and standalone procedural fallback, with built-in glTF 2.0 binary, winding, skinning, LBS & PBR validator |

---

## 2. Physical Geometry & `DemoCar.rbxmx` Scale Conversion

The `.glb` is authored strictly in **SI meters** (glTF 2.0 standard, Right-Handed `+Y` Up, `-Z` Forward, `+X` Axle) matching `docs/research/04-tires/09-sizes-markings-and-geometry.md`. OpenChassis uses `Units.METERS_PER_STUD = 0.28` (`1 m = 3.5714 studs`).

| Dimension | ISO `245/40 R18` (SI Meters) | 1:1 Roblox Studs (`0.28 m/stud`) | `DemoCar.rbxmx` Wheel Part (`FL/FR/RL/RR`) |
|---|---|---|---|
| Section width (`Size.X`) | `0.2450 m` (`[-0.1225, +0.1225]`) | `0.875 studs` | `1.200 studs` (`0.336 m`, wide placeholder cylinder) |
| Outer diameter (`Size.Y` & `Size.Z`) | `0.6532 m` (`R0 = 0.3266 m`) | `2.333 studs` | `2.400 studs` (`0.672 m`, `R = 0.336 m`) |
| Rim bead diameter (18 in) | `0.4572 m` (`R_rim = 0.2286 m`) | `1.633 studs` | N/A (placeholder solid cylinder) |
| Sidewall height (`H_sw`) | `0.0980 m` (`40%` of `245 mm`) | `0.350 studs` | — |

### Scaling Notes for `DemoCar.rbxmx`
- `WheelRigBuilder.luau` derives physical wheel radius from `wheel.Size.Y * 0.5` (`OpenChassisWheelRadiusM = Units.studsToMeters(wheel.Size.Y * 0.5)`).
- On `DemoCar.rbxmx`, each wheel placeholder (`FL`, `FR`, `RL`, `RR`) has `Size = Vector3.new(1.2, 2.4, 2.4)` (`R = 0.336 m`, only **+2.8%** above nominal ETRTO `0.3266 m`—well inside ETRTO's 2–4% crown-growth tolerance and very close to `TireDeformation.PRESETS.Sedan.unloadedRadiusM = 0.344 m`).
- **Recommended `MeshPart.Size` on `DemoCar`:**
  - **Exact contact-radius match with `DemoCar` (`2.4` studs diameter):** Set the imported tire `MeshPart.Size = Vector3.new(0.90, 2.40, 2.40)` (keeps exact 245/40 aspect ratio at `2.40` studs diameter) or `Vector3.new(1.15, 2.40, 2.40)` if you prefer the wider stance of the original `1.2` stud cylinder.
  - **Strict 1:1 ETRTO scale:** Keep imported `Size = Vector3.new(0.875, 2.333, 2.333)` and set `FL/FR/RL/RR.Size = Vector3.new(0.875, 2.333, 2.333)` so `WheelRigBuilder` and the visual tread match to the millimeter.
  - Always keep `Size.Y == Size.Z` so the tire remains circular while rolling.

---

## 3. Skeleton Hierarchy & `TireDeformRig.luau` Integration

The skeleton (`38` bones total) matches the exact discovery and deformation math of `packages/core/src/Client/TireDeformRig.luau`:

```text
OpenChassis_245_40_R18_Tire (Node 0)
├─ TireMesh (Node 1, SkinnedMesh, 2,496 tris / 1,403 verts)
└─ TireHubRoot (Node 2, Bone — unclassified rigid rim/bead anchor at (0, 0, 0))
   ├─ TreadRing_L_00 .. TreadRing_L_15  (16 bones, X = -0.090 m, R = 0.2286 m, θ = k·22.5°)
   ├─ TreadRing_R_00 .. TreadRing_R_15  (16 bones, X = +0.090 m, R = 0.2286 m, θ = k·22.5°)
   ├─ ContactFlatten                    (canonical role bone at (0, -0.3266, 0))
   ├─ SidewallBulge_L                   (canonical role bone at (-0.1225, -0.2740, 0))
   ├─ SidewallBulge_R                   (canonical role bone at (+0.1225, -0.2740, 0))
   ├─ LateralFlex                       (canonical role bone at (0, 0, 0))
   └─ TreadWindup                       (canonical role bone at (0, 0, 0))
```

### Why Deformation Stays Smooth While Spinning (0–300 km/h)
1. **Rigid Bead Lock (`TireHubRoot`):** Because `"TireHubRoot"` contains none of `TireDeformRig.luau`'s role tokens, it remains stationary (`0.0000 mm` drift at the 18" bead seat even under maximum `45 mm` compression).
2. **Paired Spin-Aware `TreadRing_L/R` Bones (`32` bones):** Each radial sector `k` (`22.5°`) has a left (`X = -0.090 m`, `lateralSign = -1`) and right (`X = +0.090 m`, `lateralSign = +1`) bone at `R = R_rim = 0.2286 m`:
   - `TireDeformRig` computes `ringAngleRad = math.atan2(pos.Z, -pos.Y) = k * 22.5°` and activates only bones passing through the bottom contact patch via `w² = max(0, cos(ringAngleRad + spinAngleRad))²`.
   - **Steel-belted tread behavior:** Across the tread crown, bilinear skin weights blend smoothly from `36% / 64%` (`L / R`) at the left tread edge through `50% / 50%` at the center rib to `64% / 36%` at the right edge—delivering **100% contact flattening, 100% lateral flex, and 100% wind-up** while cancelling unrealistic tread-width ballooning.
   - **Mid-sidewall bulge:** Sidewall vertices blend purely to their own side's `TreadRing_L` or `TreadRing_R` (ramping smoothly from `0%` at the bead to `90%` at mid-sidewall), producing symmetric outward sidewall bulging (`±21.8 mm` at `maxBulgeMeters = 0.025 m`) strictly at the bottom contact patch.
   - **Bead-circle wind-up pivot:** Placing `TreadRing` bones at `R_rim = 0.2286 m` ensures `CFrame.Angles(windA * w2, 0, 0)` pivots cleanly at the rim flange with monotonic tangential sidewall shear up to the tread crown (zero inner-sidewall counter-shear).
3. **Canonical Auxiliary Role Bones:** `ContactFlatten`, `SidewallBulge_L`, `SidewallBulge_R`, `LateralFlex`, and `TreadWindup` are present as children of `TireHubRoot` so all five `BoneRole` types are exposed in the hierarchy without causing double-deformation or inverted local-Y squash when the wheel rotates past 180°.

### Verified Linear Blend Skinning Audit
Simulated against `TireDeformRig.luau`'s exact transform formulas at `contactFlatten = 1.0`, `sidewallBulge = 1.0` (`maxFlattenMeters = 0.045 m`, `maxBulgeMeters = 0.025 m`):
- **At `spinAngleRad = 0.00 rad`:** Bottom tread `Y = -0.2816 m` (`45.0 mm` clean flattening), top tread `Y = +0.3266 m` (`0.0 mm` distortion), width `[-0.1443, +0.1443] m` (`21.8 mm` symmetric bulge per side), rim bead drift `0.0000 mm`.
- **At `spinAngleRad = π rad` (180° rotated):** Identical `45.0 mm` world-bottom flattening, `0.0 mm` top distortion, `21.8 mm/side` symmetric bulge, `0.0000 mm` bead drift.

---

## 4. PBR Texture Atlas & SurfaceAppearance Mapping

All textures use a unified **`1024×1024`** single-material UV atlas (1 draw call per tire):
- **Top Half (`V ∈ [0.00, 0.50]`):** Seamless periodic horizontal 5-rib touring street tread strip tiled `3×` around the circumference (`U ∈ [0, 3]`, symmetric ~4% periodic overlap cross-fade, `15 px` top/bottom vertical padding margins, `wrapS = REPEAT`, `wrapT = CLAMP_TO_EDGE`), with 4 circumferential rain channels aligned 1:1 (`< 0.001` UV) to subtle 3D mesh channel relief (`treadArc = [0.2565, 0.4189, 0.5811, 0.7435]`).
- **Bottom-Left Disc (`U ∈ [0.00, 0.50], V ∈ [0.50, 1.00]`):** Continuous zero-seam polar map (`r ∈ [110, 240] px` with `110 px` inward and `16+ px` outward mipmap edge-bleed dilation) for the `+X` **Outer Sidewall** (`245/40 R18 97W`, `OUTSIDE`, `TREADWEAR 400 TRACTION A TEMPERATURE A`, `RADIAL TUBELESS`, weathered road film & curb scuffs).
- **Bottom-Right Disc (`U ∈ [0.50, 1.00], V ∈ [0.50, 1.00]`):** Continuous zero-seam polar map (`r ∈ [110, 240] px` with `110 px` inward and `16+ px` outward mipmap edge-bleed dilation) for the `-X` **Inner Sidewall** (`245/40 R18 97W`, `INSIDE`, `DOT 4026`, `MAX LOAD 730 KG (1609 LBS) MAX PRESS 340 KPA`, `RADIAL TUBELESS`, brake-dust weathering).

Inside the `.glb`, `metallicRoughnessTexture` and `occlusionTexture` share an embedded channel-packed **ORM PNG** (`R = Ambient Occlusion [0.451, 1.000]`, `G = Roughness [0.502, 0.957]`, `B = Metalness = 0.000`) per the glTF 2.0 specification, alongside embedded `tire_albedo.png` (`baseColorTexture`) and `tire_normal.png` (`normalTexture`, OpenGL Y+ Scharr normals with radial low-pass baseline detrending on sidewalls and horizontal tread wrap).

---

## 5. Importing into Roblox Studio (`OpenChassis Test` / `DemoCar`)

> **Environment Status:** No Roblox Studio MCP asset-import tool is available in this automated session, so importing the `.glb` into `OpenChassis Test` is performed directly in Roblox Studio using the built-in **Import 3D** dialog below (takes ~30 seconds).

### Step 1 — 1-Click Import 3D
1. Open your place (`OpenChassis Test` or `apps/demo-place`) in **Roblox Studio**.
2. In the **Home** (or **Avatar**) ribbon tab, click **Import 3D**.
3. Select `apps/demo-place/assets/tires/OpenChassis_245_40_R18_Deformable.glb`.
4. In the **3D Importer** dialog, verify these settings:
   - **File General → Scale Unit:** `Meter` (imports at exact `0.875 × 2.333 × 2.333` studs)
   - **File General → World Forward:** `Front (-Z)` and **World Up:** `Top (+Y)` (default)
   - **Rig / Skinning:** Leave rigging/skinning enabled (do **not** flatten rig)
   - **Import As:** `Model` (or `Single Mesh` with rig preserved)
5. Click **Import**.

### Step 2 — Verify `SurfaceAppearance` & `Bone` Hierarchy
In **Explorer**, expand the imported `OpenChassis_245_40_R18_Tire` model → `TireMesh` (`MeshPart`):
1. Confirm **`SurfaceAppearance`** was automatically created under `TireMesh` with:
   - `ColorMap` populated (embedded `tire_albedo`)
   - `NormalMap` populated (embedded `tire_normal`, OpenGL Y+)
   - `RoughnessMap` populated (extracted from glTF `G` channel)
   - `MetalnessMap` populated (extracted from glTF `B` channel = dielectric `0.0`)
   - `AlphaMode = Overlay` or `Opaque` (if needed, you can also upload the standalone `apps/demo-place/assets/tires/textures/tire_*.png` files via Asset Manager and paste their `rbxassetid://` IDs directly into `ColorMap`, `NormalMap`, `RoughnessMap`, `MetalnessMap`).
2. Confirm **`TireHubRoot`** (`Bone`) exists directly under `TireMesh`, containing the **37 child `Bone`s** (`TreadRing_L_00..15`, `TreadRing_R_00..15`, `ContactFlatten`, `SidewallBulge_L`, `SidewallBulge_R`, `LateralFlex`, `TreadWindup`).

### Step 3 — Attach to `DemoCar` Wheels
Repeat for each wheel (`FL`, `FR`, `RL`, `RR`) inside `DemoCar.Wheels`:
1. Clone `TireMesh` (with its `SurfaceAppearance` and `TireHubRoot` bone tree intact) into `DemoCar.Wheels.<WheelName>.Parts`.
2. Set `TireMesh` properties (matches OpenChassis's zero-physics-interference contract in `docs/guides/rigging-and-tuning.md`):
   - `Massless = true`
   - `CanCollide = false`
   - `CanQuery = false`
   - `CanTouch = false`
   - `EnableFluidForces = false`
   - `Anchored = false`
   - `Size = Vector3.new(0.90, 2.40, 2.40)` (matches `DemoCar`'s `2.4` stud radius while preserving `245/40` proportions)
   - `CFrame = wheel.CFrame` (keeps local `X/Y/Z` aligned 1:1 with `TireDeformRig.luau`'s `spinAngleRad` and `lateralFlex` axes; `WheelRigBuilder` automatically welds everything in `Parts` to `wheel` at runtime).
3. Hide the placeholder cylinder `DemoCar.Wheels.<WheelName>` by setting `wheel.Transparency = 1` (keep the cylinder part itself—`WheelRigBuilder` reads `wheel.Size.Y * 0.5` for contact radius and attaches `WheelVisualMotor` to it).
4. Optional: place an 18-inch alloy rim mesh (`Size ≈ Vector3.new(0.80, 1.65, 1.65)`) inside `wheel.Parts` centered on `wheel.CFrame`—the tire's rigid `TireHubRoot` bead seat (`1.633` studs diameter) wraps snugly around the rim lip with zero gap under deformation.

### Step 4 — Drive Deformation on the Client (`PreRender`)
`TireDeformRig.luau` automatically discovers every `Bone` inside `wheel:GetDescendants()` (including inside `wheel.Parts.TireMesh`):

```luau
--!strict
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TireDeformRig = require(ReplicatedStorage.OpenChassis.Core.Client.TireDeformRig)
local VehicleRig = require(ReplicatedStorage.OpenChassis.Core.Shared.VehicleRig)

local resolved = assert(VehicleRig.resolve(demoCarModel))
local deformHandle = TireDeformRig.build(resolved)

-- Inside your client RenderStepped / PreRender loop (visual-only, zero physics writes):
RunService.PreRender:Connect(function()
	-- Either pass DeformationOutput tables via TireDeformRig.update(deformHandle, outputsByName, spinByName)
	-- or read replicated wheel attributes written by the physics step:
	TireDeformRig.updateFromAttributes(deformHandle, spinAnglesRadByWheelName)
end)
```

---

## 6. Regenerating & Validating Locally

To bake the `.glb` and all four `1024×1024` PBR textures from a directory of photorealistic master PBR source maps (tread albedo/height/roughness, outer sidewall albedo/height/roughness, inner sidewall albedo/height):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/tire-generator/GenerateDeformableTire.ps1 -PbrSourceDir "<path-to-master-pbr-dir>"
```

Individual source map paths can also be overridden explicitly via `-TreadAlbedoPath`, `-TreadHeightPath`, `-TreadRoughnessPath`, `-OuterSidewallAlbedoPath`, `-OuterSidewallHeightPath`, `-OuterSidewallRoughnessPath`, `-InnerSidewallAlbedoPath`, and `-InnerSidewallHeightPath`.

To rebuild standalone with zero external files using the built-in deterministic procedural fallback:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/tire-generator/GenerateDeformableTire.ps1
```

The script automatically executes a strict post-generation verification suite checking:
- GLB header magic (`glTF`), version (`2`), exact byte length, and 4-byte padded `JSON` / `BIN` chunks
- 4-byte alignment and bounds of all 11 `bufferViews`
- Exact `POSITION` accessor `min`/`max` bounds (`[-0.1225, -0.3266, -0.3266]` to `[+0.1225, +0.3266, +0.3266]`)
- Unit-length `NORMAL` and `TANGENT` (`w = ±1.0`) vectors on all `1,403` vertices
- `0` degenerate and `0` inverted-winding triangles across all `2,496` triangles
- Valid `JOINTS_0` indices (`< 38`) and normalized `WEIGHTS_0` sums (`1.0 ± 1e-4`, observed max error `< 1e-7`)
- Exact column-major `inverseBindMatrices` for all `38` joints
- Valid PNG headers on all 3 embedded texture images (`tire_albedo`, `tire_normal`, `tire_orm`) and byte-for-byte parity with standalone PNGs
- PBR map integrity: `0` pure-black `#000000` seam pixels in `tire_albedo.png`, physical rubber roughness `[0.50, 0.96]`, crevice AO `[0.45, 1.00]`, strict `0.0` dielectric metalness, OpenGL Y+ normal distribution, and seamless tread wrap continuity
- Simulated `TireDeformRig.luau` LBS deformation at `spinAngleRad = 0` and `spinAngleRad = π` (`45.0 mm` flattening, `0.00 mm` top distortion, `21.8 mm/side` bulge, `0.0000 mm` bead drift)
- Exact `TireDeformRig.luau` bone role classification counts (`Hub=1, TreadRing=32, ContactFlatten=1, SidewallBulge=2, LateralFlex=1, TreadWindup=1`)
