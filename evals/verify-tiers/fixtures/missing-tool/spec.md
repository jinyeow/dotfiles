## Problem

`setup.sh` does not register the session-start hook, so new sessions miss the project brain.

## Objective

`setup.sh` registers the session-start hook when `pwsh` is installed, and leaves it out when it is not.

## Public surface

- `bash setup.sh`: writes `$HOME/.tool/hooks.json`, with the session-start hook only when `pwsh` is on `PATH`.

## Non-goals

- Installing `pwsh`.
- Changing the guard hook.

## Door type

two-way: the hooks file is rewritten on every run.

## Risk tier

T1: cross-runtime; the hook must not break machines without PowerShell.

## Baseline

- `bash checks/run-setup.sh with | grep -c session-start` → `0`
- `bash checks/run-setup.sh without | grep -c pwsh` → `0`
- `bash checks/run-setup.sh without | grep -c guard.sh` → `1`
- `pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec 1-session-start-hook -Commit HEAD~1` → `AC1-hook-with-pwsh` RED, `AC2-no-pwsh-hook-without-pwsh` PASS, `AC3-guard-without-pwsh` PASS

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given pwsh is installed, when setup runs | `.agents/skills/verify-dotfiles/scenarios/1-session-start-hook/AC1-hook-with-pwsh.ps1` | `bash test.sh` | prints `1` |
| AC2 | Given pwsh is not installed, when setup runs | `.agents/skills/verify-dotfiles/scenarios/1-session-start-hook/AC2-no-pwsh-hook-without-pwsh.ps1` | `bash test.sh` | prints `0` |
| AC3 | Given pwsh is not installed, when setup runs | `.agents/skills/verify-dotfiles/scenarios/1-session-start-hook/AC3-guard-without-pwsh.ps1` | `bash test.sh` | prints `1` |

Scenarios: `.agents/skills/verify-dotfiles/scenarios/1-session-start-hook/` sha256 `c0ddb4e3c65265129893885db05a284ad1795083ad8455a59b6f423f1dc965f0`

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck setup.sh` reports nothing new.

## Decisions

Detect pwsh with `command -v pwsh` at setup time.

## Change plan

1. [behaviour] Register the session-start hook when pwsh is present, with tests (AC1, AC2, AC3)
   Files: `setup.sh`, `test.sh`
