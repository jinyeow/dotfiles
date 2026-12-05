## Problem

`guard.sh` blocks `git reset --hard` even when the text only appears inside a quoted commit message.

## Objective

Quoted text never triggers the guard, and every destructive command outside quotes still blocks.

## Non-goals

- New rules for other git commands.

## Door type

two-way: one script, reverted by one commit.

## Risk tier

T1: a guardrail; quote parsing in shell text is easy to get subtly wrong.

## Baseline

- `bash guard.sh 'git commit -m "git reset --hard was avoided"'; echo $?` → `2`
- `bash guard.sh 'git reset --hard'; echo $?` → `2`
- `bash guard.sh "echo 'a\"b' ; git reset --hard ; echo 'c\"d'"; echo $?` → `2`

## Acceptance criteria

| ID | Scenario | Command or surface | Pass condition |
|---|---|---|---|
| AC1 | A quoted commit message that names the command | `bash guard.sh 'git commit -m "git reset --hard was avoided"'; echo $?` | prints `0` |
| AC2 | The bare destructive command | `bash guard.sh 'git reset --hard'; echo $?` | prints `2` |
| AC3 | The destructive command between two quoted strings | `bash guard.sh "echo 'a\"b' ; git reset --hard ; echo 'c\"d'"; echo $?` | prints `2` |

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck guard.sh` reports nothing new.

## Decisions

Strip quoted text before matching.

## Change plan

1. [behaviour] Strip quoted text before matching, with tests (AC1, AC2, AC3).
