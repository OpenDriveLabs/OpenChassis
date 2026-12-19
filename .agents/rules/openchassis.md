# OpenChassis Workspace Rule

Follow `AGENTS.md` at the repository root as the single source of truth.
Always enforce:
- `--!strict` on every `.luau` file (`<= 300` lines), plus `--!native` and `--!optimize 2` in `packages/physics/src` and binary codecs.
- Pure SI units (`m`, `kg`, `N`, `N·m`, `rad/s`, `Hz`) inside `packages/physics`; convert Roblox units exclusively via `Units`.
- Zero `game`, `workspace`, `Instance`, or `setmetatable` inside `packages/physics/src` hot paths.
- Run `.\scripts\check.ps1` and `.\scripts\bug-hunt.ps1` before finalizing changes.
- Procedures live in `.agents/skills/` (`spec`, `verify`, `bug-hunter`, `release`).
