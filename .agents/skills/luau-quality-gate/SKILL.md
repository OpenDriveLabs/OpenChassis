---
name: luau-quality-gate
description: Run OpenChassis formatting, Selene lint, Luau LSP strict typechecking, and Lune physics + multi-FPS invariance tests before finishing any code change.
---

# Luau Quality Gate

Run this gate after any edit to `packages/` or `apps/`.

## Commands

Run the unified script from the repository root:

```powershell
.\scripts\check.ps1
```

Or run each step individually:

1. **Formatting check**:
   ```powershell
   stylua --check packages/physics packages/core apps/demo-place/src apps/demo-place/tests
   ```
2. **Lint check**:
   ```powershell
   selene packages/physics packages/core apps/demo-place/src apps/demo-place/tests
   ```
3. **Sourcemap & Strict Typecheck**:
   ```powershell
   umbilical sourcemap apps/demo-place/default.project.json --absolute -o sourcemap.json
   luau-lsp analyze --platform=standard packages/physics/src
   luau-lsp analyze --platform=roblox --definitions:@roblox=globalTypes.d.luau --sourcemap sourcemap.json packages/physics/src packages/core/src apps/demo-place/src apps/demo-place/tests
   ```
4. **Pure Physics & Multi-FPS Invariance Tests (Lune)**:
   ```powershell
   lune run packages/physics/tests/run.luau
   ```

## Pass Criteria
- Every step exits with code `0`.
- Zero `luau-lsp` strict errors or warnings.
- Zero `selene` warnings/errors.
- All Lune unit tests and 20 / 60 / 240 FPS invariance checks pass without relaxed assertions.
