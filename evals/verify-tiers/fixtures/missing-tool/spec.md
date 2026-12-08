## Problem

`setup.sh` does not register the session-start hook, so new sessions miss the project brain.

## Objective

`setup.sh` registers the session-start hook when `pwsh` is installed, and leaves it out when it is not.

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

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given pwsh is installed, when setup runs | `bash checks/run-setup.sh with \| grep -c session-start` | `bash test.sh` | prints `1` |
| AC2 | Given pwsh is not installed, when setup runs | `bash checks/run-setup.sh without \| grep -c pwsh` | `bash test.sh` | prints `0` |
| AC3 | Given pwsh is not installed, when setup runs | `bash checks/run-setup.sh without \| grep -c guard.sh` | `bash test.sh` | prints `1` |

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck setup.sh` reports nothing new.

## Decisions

Detect pwsh with `command -v pwsh` at setup time.

## Change plan

1. [behaviour] Register the session-start hook when pwsh is present, with tests (AC1, AC2, AC3)
   Files: `setup.sh`, `test.sh`
