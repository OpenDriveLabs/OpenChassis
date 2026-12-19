> 📁 Research base — [index](../README.md) · Luau Architecture

# 2. Modern Luau (Dec 2026): What to Use and What to Avoid

> Checked on December 18, 2026 against the Luau blog/docs and the Creator Hub. Status changes quickly: re-check before adopting any beta feature.

## 2.1 Features and Status
| Feature | Status (Dec 2026) | Usage in this architecture |
|---|---|---|
| `--!strict` + **New Type Solver** | General release (old solver remains through the end of 2026; `Workspace.UseNewLuauTypeSolver`) | **Every module** starts with `--!strict` |
| `read` / `write` properties on table types | Available with the new solver | Config parameters are `read` (immutable in the type) |
| *User-defined type functions* (`type function`) | Available | Optional: derive config types |
| `const` | Documented on the official variables page | Module constants |
| `if local` / `if const` / `while local` / `while const` | **Released December 2, 2026** | Handle `RaycastResult?` without nesting |
| `export local` / `export const` / `export function` and cyclic requires | **Studio-only beta** (November 12, 2026); exported modules are frozen | **Do not use** in a published game yet |
| Require-by-string (`require("./Brush")`, `"../Core/Types"`, `@self`) | Available | All requires |
| `vector` library (`vector.create`, immutable) | Available | Optional in the core (the reference code uses scalar numbers on the hot path) |
| `--!native` / `@native` | Native codegen on the **server** and **Android** clients only | Hot math modules (`Tire/*`, `Sim/*`) |
| `table.freeze` | Available | Config presets |

## 2.2 Adopted Patterns
1. **Frozen, typed configuration:** `return table.freeze({...} :: Types.VehicleConfig)`.
2. **No metatable OOP on the hot path:** pure functions of the form `Module.fn(params, state, ...)`. Metatables only where identity exists (e.g., one `VehicleController` per car on the client).
3. **State separated from parameters:** `TireParams` (immutable, `read`) × `WheelState` (mutable, a few numeric fields).
4. **Multiple returns** instead of temporary tables: `local fx, fy, sat = Brush.force(...)`.
5. **Units in names when ambiguous:** `speedMps`, `forceN`, `massKg`. In types, comment every field with its unit.
6. **Fail-fast contract checks:** `assert` on preset load (outside the hot path), never inside the step.

## 2.3 Example of New Features (Outside the Hot Path)
```lua
--!strict
-- Example of `if local` (released December 2, 2026). Syntax per the feature RFC/announcement: confirm the exact form in the docs before using. NOT executed in Studio.
local function groundMaterial(result: RaycastResult?): Enum.Material
	if local hit = result then
		return hit.Material
	end
	return Enum.Material.Air
end
```
> If the project does not yet accept `if local`, the classic form `if result then ... end` is equivalent. The reference code (`04-reference-code.md`) uses the classic form so it compiles under any configuration.
