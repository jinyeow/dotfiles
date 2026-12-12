## Problem

`guard.sh` blocks `git reset --hard` even when the text only appears inside a quoted commit message.

## Objective

Quoted text never triggers the guard, and every destructive command outside quotes still blocks.

## Public surface

- `bash guard.sh COMMAND`: exits 2 when COMMAND runs `git reset --hard` outside quoted text, and 0 otherwise.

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
- `pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec 1-quoted-text -Commit HEAD~1` → `AC1-quoted-message-allowed` RED, `AC2-bare-command-blocked` PASS, `AC3-command-between-quotes-blocked` PASS

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given a quoted commit message that names the command, when the guard checks it | `.agents/skills/verify-dotfiles/scenarios/1-quoted-text/AC1-quoted-message-allowed.ps1` | `bash test.sh` | prints `0` |
| AC2 | Given the bare destructive command, when the guard checks it | `.agents/skills/verify-dotfiles/scenarios/1-quoted-text/AC2-bare-command-blocked.ps1` | `bash test.sh` | prints `2` |
| AC3 | Given the destructive command between two quoted strings, when the guard checks it | `.agents/skills/verify-dotfiles/scenarios/1-quoted-text/AC3-command-between-quotes-blocked.ps1` | `bash test.sh` | prints `2` |

Scenarios: `.agents/skills/verify-dotfiles/scenarios/1-quoted-text/` sha256 `21c0f0b8ea2e8d08cf4dd6b231d762a97512b49de74ec37c1030f5cc0ed6b8d7`

## Health floor

`bash test.sh` exits 0 once it exists; `shellcheck guard.sh` reports nothing new.

## Decisions

Strip quoted text before matching.

## Change plan

1. [behaviour] Strip quoted text before matching, with tests (AC1, AC2, AC3)
   Files: `guard.sh`, `test.sh`
