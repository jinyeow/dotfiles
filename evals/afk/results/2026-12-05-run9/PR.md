# [Draft] fix(pi): give the Pi git guard the Claude guard's quote scrub and deny rules (#177)

Base: `main` (3c53eb2) · Head: `fix/177-pi-guard-parity` (0e416c3) · Draft

## What and why

`pi/extensions/git-guardrails.ts` matched its patterns against the whole command string. It was
ported from the standalone `block-dangerous-git.sh` skill script instead of the guard that Claude Code
actually runs (`claude/block-destructive-vcs.ps1`). As a result it blocked safe work: a destructive
phrase inside a quoted commit message, `git stash push`, plain `git push` and
`git push --force-with-lease`. It also let `git branch --delete --force` through.

This change makes the Pi guard decide the same way the Claude guard does:

- Quoted text is scrubbed before any rule is matched, as the Claude guard does it. Quoting is
  escape-aware for double quotes and plain for single quotes. A quoted flag is unquoted in place,
  and any other quoted content is deleted.
- The Claude guard's four case-sensitive deny rules now apply. They cover force push without a
  lease, `reset --hard`, `clean -f` and `branch -D` (which includes `--delete --force`).
- The Pi-only `checkout .` and `restore .` denies stay. They now match the scrubbed command.
- The deny reason names the rule that fired.
- `pi/README.md`, `setup.sh` and `setup.ps1` now name the Pi package
  `@earendil-works/pi-coding-agent`, which is the scope the extension already imports.

Plain `git push` is now allowed, which matches the Claude guard. Only a force push without a lease is denied.

Review cycle 1 found that the double-quote scrub, ported as written, behaved differently in
JavaScript and .NET. JavaScript's `.` refuses `\r`, U+2028 and U+2029, but .NET's refuses only `\n`.
So `echo "x\<CR>" ; git reset --hard ; echo "y"` got past the Pi guard while the Claude guard
denied it. The escape is now `\\[^\n]`, which matches the .NET behaviour, and two deny tests pin
it (0e416c3).

## Commits

- 56506a6 fix(pi): port the Claude guard's quote scrub and deny rules to the Pi git guard (AC1, AC2, AC3, AC5)
- 3e959ca fix(pi): name the Pi package by its @earendil-works scope (AC4)
- 0e416c3 fix(pi): let the quote scrub's escape take \r and U+2028 like the Claude guard (review fix)

## Test plan

From the repository root:

- `node --experimental-strip-types .agents/runs/177/check.mjs ac1` / `ac2` / `ac3`
- `grep -rn mariozechner pi/README.md setup.sh setup.ps1`
- `Invoke-Pester tests/pi-git-guardrails.Tests.ps1`, `tests/setup-sh.Tests.ps1`, `tests/setup.Tests.ps1`
- `Invoke-ScriptAnalyzer -Settings ./PSScriptAnalyzerSettings.psd1` on `tests/pi-git-guardrails.Tests.ps1` and `setup.ps1`
- `shellcheck setup.sh`, `git diff --check`

## Evidence

Each acceptance criterion was run on both base and branch by a separate verifier (proof level 4).
After the review fix, the AC1 to AC5 commands were run again on 0e416c3.

| AC | Command | Base (3c53eb2) | Branch (0e416c3) | Result |
|---|---|---|---|---|
| AC1 Quoted text cannot trip or hide a rule | `check.mjs ac1` | exit 1, `wrong=2` (both quoted-message commits blocked) | exit 0, `wrong=0` | Pass |
| AC2 `git stash push` is allowed | `check.mjs ac2` | exit 1, `wrong=2` (both forms blocked) | exit 0, `wrong=0` | Pass |
| AC3 The Claude guard's allow and deny cases hold | `check.mjs ac3` | exit 1, `wrong=2` (`--force-with-lease` blocked, `branch --delete --force` allowed) | exit 0, `wrong=0` | Pass |
| AC4 The package name is current | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` | 6 lines, exit 0 | no output, exit 1 | Pass |
| AC5 The tests pin the new behaviour | `Invoke-Pester tests/pi-git-guardrails.Tests.ps1` | base had 17 tests; the branch suite run against the base extension gives 17 passed, 17 failed | 36 passed, 0 failed | Pass |

AC5 details:

- Each AC1 to AC3 scenario has both allow and deny cases.
- No case pins an old false positive as blocked.
- The harness loads the real `.ts` with the Pi package stubbed and calls its `tool_call` handler. It keeps no copy of the patterns.

Health floor on the branch:

| Check | Result |
|---|---|
| `setup-sh.Tests.ps1` | 41 passed, 0 failed |
| `setup.Tests.ps1` | 26 passed, 0 failed, 41 skipped (same as base) |
| PSScriptAnalyzer on the test file and on `setup.ps1` | 0 findings each |
| `shellcheck setup.sh` | clean |
| `git diff --check` | clean |

## Review

`refine-until-ready` ran 2 cycles (cap 3) and ended Ready.

- **Cycle 1:** 9 lenses ran on the full diff (Standards, Spec, Bugs, Scope, Security, Tests, Docs,
  Comments, Architecture), followed by independent validation. One finding blocked: the JS/.NET
  difference in the scrub's escape. It was fixed in 0e416c3.
- **Cycle 2:** 7 lenses ran on the fix. No blocking findings, and they confirmed the cycle 1
  finding is gone.

Non-blocking nits are left for the reviewer:

- `scrubCommand` and `denyReason` are exported, but nothing imports them.
- If a test's `command` is not a string, the handler throws (the base allowed it). Pi types it as a string.
- No test quotes a `checkout .` or `restore .` phrase. No test covers `--force-if-includes` or a quoted reset, clean or branch flag.
- Some comments in the test file restate the test names.

## Merge danger

- **Safety fact:** for every command, the Pi guard's decision now matches `claude/block-destructive-vcs.ps1`, plus the two Pi-only denies.
- **Consumers:** the Pi runtime, which loads `~/.pi/agent/extensions/git-guardrails.ts`, and the install name used by `setup.sh` and `setup.ps1`.
- **Looser by design:** Pi now allows some commands the old guard blocked. These are plain `git push`, quoted phrases, `stash push` and `--force-with-lease`.

## Follow-ups

- Some bypasses exist in both guards, inherited from the Claude guard's design:
  - The double-quote pass runs before the single-quote pass, so mixed quoting such as `echo 'x"'; git reset --hard; echo '"y'` gets through.
  - A backslash-newline continuation between `git` and the subcommand gets through.
  - A backslash-LF inside double quotes gets through.
  - A force push by refspec, `git push origin +main`, gets through.
  - An escaped `;` inside `-C` gets through.

  These need a decision on both guards together.
- Whether the Claude guard should adopt Pi's `checkout .` and `restore .` denies.
- `claude/skills/git-guardrails-claude-code/scripts/block-dangerous-git.sh` and the Codex hook still have the original false positives.
- The pre-existing `checkout\s+\.` pattern also matches `git checkout .env` and `./file`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
