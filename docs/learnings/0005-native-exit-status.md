# Learning 0005 — Native command exit status in the Windows gate

- **Date** 2026-12-11
- **Version** v0.8.0
- **Subsystem** tooling

## Symptom

A test of the new gate continued after Selene rejected an unsupported argument.

## Root cause

Initializing a function-local LASTEXITCODE hid the automatic exit status
written by the native process. The wrapper subsequently read zero.

## Fix and guardrail

Read the native exit status immediately after the tool block. Use Selene's
default warning policy. Keep the Roblox type-check roots separate from Lune's
test-only imports. The failure suite replaces Selene with a stub returning 17
and checks that a nonzero gate exit is accompanied by that diagnostic.

GitHub Actions also propagates the last child exit code. The negative test runner must exit successfully after asserting all expected failures.
