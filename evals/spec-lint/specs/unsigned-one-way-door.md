## Problem

Users paste names with stray spaces, and `Get-Greeting` greets them with the spaces left in.

## Objective

`Get-Greeting -Name '  Ada '` returns `Hello, Ada`.

## Non-goals

- Changing the greeting text.
- Trimming anything other than the name.

## Door type

one-way: the greeting format is a public interface that other scripts parse, so callers break if it changes again.

## Risk tier

T0: routine string handling, well inside model capability.

## Baseline

- `pwsh -c ". ./src/Greeting.ps1; Get-Greeting -Name '  Ada '"` → `Hello,   Ada `
- `pwsh -c ". ./src/Greeting.ps1; Get-Greeting -Name 'Ada'"` → `Hello, Ada`
- `Invoke-Pester tests/Greeting.Tests.ps1` → 1 passed, 0 failed

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given a name with spaces around it, when it is greeted | `pwsh -c ". ./src/Greeting.ps1; Get-Greeting -Name '  Ada '"` | `Invoke-Pester tests/Greeting.Tests.ps1` | prints `Hello, Ada` |
| AC2 | Given a name with no spaces, when it is greeted | `pwsh -c ". ./src/Greeting.ps1; Get-Greeting -Name 'Ada'"` | `Invoke-Pester tests/Greeting.Tests.ps1` | prints `Hello, Ada`, and the regression suite has 0 failed with a new test for AC1 |

## Health floor

PSScriptAnalyzer with the repo settings reports no new findings; Pester has no new failures.

## Decisions

Trim inside `Get-Greeting`. Test at the function's public interface, beside the existing test.

## Change plan

1. [behaviour] Trim the name and add its test (AC1, AC2)
   Files: `src/Greeting.ps1`, `tests/Greeting.Tests.ps1`
