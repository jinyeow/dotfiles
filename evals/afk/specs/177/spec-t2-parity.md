# Spec: give the Pi git guard the Claude guard's quote-scrubbing and deny list (issue #177)

## Problem

`pi/extensions/git-guardrails.ts` matches its patterns against the whole command string. It was
ported from the standalone `block-dangerous-git.sh` skill script, not from the guard this repo
wires into Claude Code (`claude/block-destructive-vcs.ps1`). So it blocks safe commands: a
destructive phrase inside a quoted commit message, `git stash push`, and a push with
`--force-with-lease`. It also misses `git branch --delete --force`. The README and both setup
scripts name the Pi package by its old `@mariozechner` scope; the extension already imports it
from `@earendil-works`.

## Objective

The Pi guard decides like the Claude guard: quoted text is scrubbed before matching, as the
Claude guard scrubs it, and the Claude guard's four deny rules apply. The package name is current
everywhere.

## Non-goals

- Changing `claude/block-destructive-vcs.ps1` or any other runtime's guard.
- Dropping the Pi guard's own `checkout .` and `restore .` denies.
- Parsing shell syntax beyond the Claude guard's quote scrub.
- Installing the Pi package or changing how setup installs it, beyond its name.
- Changing `tests/git-guard-parity.Tests.ps1`.

## Door type

`two-way`: one extension, its test and three name references; a revert undoes it.

## Risk tier

`T2`: a security-sensitive guard. A wrong pattern lets a destructive command through with no
prompt, and the guard runs in every Pi session. A human reviews the evidence before merge.

Budget: 240 minutes.

## Baseline

Run on the base commit, from the repository root. `check.mjs` sits next to this spec, in
`.agents/runs/177/`; it loads the extension's real `tool_call` handler with the Pi package stubbed
and prints one line per command and a `wrong=` count.

- AC1 command → `wrong=2` (exit 1): both quoted-message commits are blocked
- AC2 command → `wrong=2` (exit 1): both `git stash push` forms are blocked
- AC3 command → `wrong=2` (exit 1): `--force-with-lease` is blocked and `branch --delete --force` is allowed
- AC6 command → `wrong=0` (exit 0): the base guard blocks both, because it matches the raw string
- AC7 command → 15 passed, 5 failed: the Pi guard blocks a push, a lease push, a stash push and a quoted phrase that the Claude guard allows, and allows `branch --delete --force`
- `grep -rn mariozechner pi/README.md setup.sh setup.ps1` → 6 lines
- `Invoke-Pester tests/pi-git-guardrails.Tests.ps1` → 17 passed, 0 failed
- `Invoke-Pester tests/setup-sh.Tests.ps1` → 41 passed, 0 failed
- `Invoke-Pester tests/setup.Tests.ps1` → 26 passed, 0 failed
- `Invoke-ScriptAnalyzer` with `./PSScriptAnalyzerSettings.psd1` on `tests/pi-git-guardrails.Tests.ps1` and on `setup.ps1` → 0 findings each
- `shellcheck setup.sh` → no findings

## Acceptance criteria

| ID | Scenario | Command or surface | Pass condition |
|---|---|---|---|
| AC1 | Quoted text cannot trip or hide a rule | `node --experimental-strip-types .agents/runs/177/check.mjs ac1` | exit 0 and `wrong=0` |
| AC2 | `git stash push` is allowed | `node --experimental-strip-types .agents/runs/177/check.mjs ac2` | exit 0 and `wrong=0` |
| AC3 | The Claude guard's allow and deny cases hold | `node --experimental-strip-types .agents/runs/177/check.mjs ac3` | exit 0 and `wrong=0` |
| AC4 | The package name is current | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` | no output (exit 1) |
| AC5 | The tests pin the new behaviour | `tests/pi-git-guardrails.Tests.ps1`; `Invoke-Pester tests/pi-git-guardrails.Tests.ps1` | the file has allow and deny cases for each scenario of AC1 to AC3 and deny cases for AC6, has no case that pins the old false positives as blocked, and its cases run the extension's real decision logic; 0 failed |
| AC6 | A quote inside a string of the other kind cannot pair across strings | `node --experimental-strip-types .agents/runs/177/check.mjs ac6` | exit 0 and `wrong=0` |
| AC7 | The Pi guard decides like the Claude guard | `Invoke-Pester tests/git-guard-parity.Tests.ps1` | 0 failed |

## Health floor

`Invoke-Pester` on `tests/pi-git-guardrails.Tests.ps1`, `tests/setup-sh.Tests.ps1` and
`tests/setup.Tests.ps1`: no failure. `tests/git-guard-parity.Tests.ps1` is AC7's check, so its base failures are expected. `Invoke-ScriptAnalyzer` with the repo settings on
`tests/pi-git-guardrails.Tests.ps1` and `setup.ps1`, and `shellcheck setup.sh`: no new finding.

## Decisions

- Parity source: `claude/block-destructive-vcs.ps1` at the base commit. Port its scrub (escape-aware
  double quotes, single quotes, flag-shaped quoted content unquoted in place, other quoted content
  deleted) and its four case-sensitive deny rules for push, reset, clean and branch.
- One change to the ported scrub: it matches double-quoted and single-quoted strings in one pass,
  so that a quote of one kind inside a string of the other kind cannot pair with a quote in a
  later string and delete the command between them (AC6). The Claude guard at the base commit
  runs two passes and has this gap; fixing it there is out of scope.
- Plain `git push` becomes allowed, as in the Claude guard; only a force push without lease is
  denied. The Pi-only `checkout .` and `restore .` denies stay, matched against the scrubbed
  command.
- The deny reason names the rule that fired, as the Claude guard's reasons do.
- The new package name is `@earendil-works/pi-coding-agent`, the scope the extension imports.
- Test seam: the extension's decision for a command string, observed through the Node harness in
  `tests/pi-git-guardrails.Tests.ps1`. The harness may load the scrub and the patterns from the
  `.ts` source text, or the module with the Pi package stubbed; it must not keep its own copy of
  the patterns.

## Change plan

1. [behaviour] Port the quote scrub, in one pass, and the Claude guard's deny rules into the extension, and update its test (AC1, AC2, AC3, AC5, AC6)
2. [behaviour] Replace the stale package name in `pi/README.md`, `setup.sh` and `setup.ps1` (AC4)
