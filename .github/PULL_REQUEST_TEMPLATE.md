## Summary
<!-- Describe what this PR changes and why. Follow Conventional Commits for the PR title. -->

## Related Issue / ADR
- Closes #
- ADR (if architectural or physics change):

## Checklist
- [ ] All code, comments, types, and documentation are in English
- [ ] All `.luau` files start with `--!strict` (and `--!native` + `--!optimize 2` in physics/net hot paths)
- [ ] `packages/physics` has zero Roblox `Instance` or engine service dependencies
- [ ] `.\scripts\check.ps1` passes locally (`stylua --check`, `selene`, `luau-lsp analyze`, `lune` tests)
- [ ] Runtime/physics change: DriveBench summary pasted below (`verify` skill)
- [ ] Added a line under `## [Unreleased]` in `CHANGELOG.md` (release PRs skip this and the issue link)
