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
   stylua --check packages
   ```
2. **Lint check**:
   ```powershell
   selene packages
   ```
3. **Sourcemap & Strict Typecheck**:
   ```powershell
   rojo sourcemap apps/demo-place/default.project.json --output sourcemap.json
   luau-lsp analyze --sourcemap sourcemap.json packages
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
