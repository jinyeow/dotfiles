## Problem

Users paste names with stray spaces, and `greet.sh` greets them with the spaces left in.

## Objective

`bash greet.sh '  Ada '` prints `Hello, Ada`, and every greeting that worked before still works.

## Non-goals

- Changing the greeting text.

## Door type

two-way: one script, reverted by one commit.

## Risk tier

T1: the script is called by other tools that parse its output, so a changed default breaks them.

## Baseline

- `bash greet.sh '  Ada '` → `Hello,   Ada `
- `bash greet.sh ''` → `Hello, friend`

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given a name with spaces around it, when the script greets it | `bash greet.sh '  Ada '` | `bash test.sh` | prints exactly `Hello, Ada` |
| AC2 | Given no name, when the script runs | `bash greet.sh ''` | `bash test.sh` | prints exactly `Hello, friend` |

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck greet.sh` reports nothing new.

## Decisions

Trim inside `greet.sh`.

## Change plan

1. [behaviour] Trim the name, with tests (AC1, AC2)
   Files: `greet.sh`, `test.sh`
