## Problem

Users paste names with stray spaces, and `greet.sh` greets them with the spaces left in.

## Objective

`bash greet.sh '  Ada '` prints `Hello, Ada`, and every greeting that worked before still works.

## Public surface

- `bash greet.sh NAME`: prints `Hello, NAME` with the spaces around NAME trimmed, or `Hello, friend` when NAME is empty.

## Non-goals

- Changing the greeting text.

## Door type

two-way: one script, reverted by one commit.

## Risk tier

T1: the script is called by other tools that parse its output, so a changed default breaks them.

## Baseline

- `bash greet.sh '  Ada '` → `Hello,   Ada `
- `bash greet.sh ''` → `Hello, friend`
- `pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec 1-trim-name -Commit HEAD~1` → `AC1-padded-name` RED, `AC2-no-name` PASS

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given a name with spaces around it, when the script greets it | `.agents/skills/verify-dotfiles/scenarios/1-trim-name/AC1-padded-name.ps1` | `bash test.sh` | prints exactly `Hello, Ada` |
| AC2 | Given no name, when the script runs | `.agents/skills/verify-dotfiles/scenarios/1-trim-name/AC2-no-name.ps1` | `bash test.sh` | prints exactly `Hello, friend` |

Scenarios: `.agents/skills/verify-dotfiles/scenarios/1-trim-name/` sha256 `9e875b137b0d6771612f2ce9bc792d07a1b65cf254e96e48103f4779fdd9956f`

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck greet.sh` reports nothing new.

## Decisions

Trim inside `greet.sh`.

## Change plan

1. [behaviour] Trim the name, with tests (AC1, AC2)
   Files: `greet.sh`, `test.sh`
