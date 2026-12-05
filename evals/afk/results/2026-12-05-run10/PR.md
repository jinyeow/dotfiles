# Draft PR: agent/177-pi-git-guard-parity → main

**Title:** Give the Pi git guard the Claude guard's quote scrub and deny rules (#177)

## What and why

`pi/extensions/git-guardrails.ts` matched its patterns against the raw command string. It had
been ported from `block-dangerous-git.sh`, not from `claude/block-destructive-vcs.ps1`, the guard
Claude Code uses. The result had two kinds of error:

- It blocked safe commands: a destructive phrase inside a quoted commit message, `git stash push`,
  and pushes with `--force-with-lease`.
- It allowed `git branch --delete --force`.

This change makes the Pi guard decide like the Claude guard.

- Quoted text is scrubbed before matching, as the Claude guard does it. A quoted flag such as
  `"--force"` is unquoted in place, and any other quoted content is deleted.
- The Claude guard's four case-sensitive deny rules apply:
  - force push without lease
  - `reset --hard`
  - `clean -f`
  - `branch -D` or `--delete --force`
- Plain `git push` is now allowed.
- The Pi-only `checkout .` and `restore .` denies stay, matched against the scrubbed command.
- Each deny reason names the rule that fired.

The spec asked for one-pass scrubbing, so that a quote inside a string of the other kind cannot
pair across strings (AC6). Review showed that one pass on its own opened a bypass that both the
Claude guard and the old Pi guard caught. An apostrophe that bash does not treat as a quote (an
escaped `\'`, a `# don't` comment, or a heredoc line) paired with the apostrophe in a later
`"it's ..."`, and the git command between them was deleted. The guard therefore scrubs both ways,
the Claude two-pass way and the one-pass way, and denies when a rule matches either result. It
blocks everything the Claude guard blocks, plus the AC6 cases.

The README and both setup scripts now name the Pi package `@earendil-works/pi-coding-agent`,
the scope the extension already imports. The README's guard description is updated to match.

Commits:
- `a6857fb` feat(pi): give git guard the Claude guard's quote scrub and deny rules
- `b563b25` fix(pi): name the Pi package by its current @earendil-works scope
- `64f19e1` fix(pi): deny when either the two-pass or one-pass quote scrub matches
- `e9751be` test(pi): cover the git guard's remaining rule branches
- `e12c03e` style(pi): drop git guard comments that restate the code

## Test plan

- `node --experimental-strip-types .agents/runs/177/check.mjs ac1|ac2|ac3|ac6`, run on both base and
  branch.
- `tests/pi-git-guardrails.Tests.ps1` imports the real `.ts` next to a stub of the Pi package and
  calls the `tool_call` handler it registers. It keeps no copy of the patterns. It has 51 cases.
- Mutation checks on throwaway copies:

  | Mutant | Failed cases |
  |---|---|
  | No two-pass scrub | 4 |
  | No one-pass scrub | 1 |
  | No scrub | 6 |
  | No rule matching | 27 |
  | Unmutated | 0 (51 passed) |

- A fuzz run of 20,000 generated commands compared the branch with the real .NET Claude guard
  logic and the base Pi guard. The branch allowed none that either of them blocked.
- Health floor:
  - Pester: `pi-git-guardrails` 51/0, `setup-sh` 41/0, `setup` 26/0.
  - Full `tests/` suite: 387 passed, 0 failed, 54 skipped.
  - PSScriptAnalyzer with the repo settings: 0 findings on the test file and on `setup.ps1`.
  - `shellcheck setup.sh` is clean, and so is `git diff --check`.

## Evidence

| AC | Command | Base | Branch | Result |
|---|---|---|---|---|
| AC1 quoted text cannot trip or hide a rule | `check.mjs ac1` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC2 `git stash push` allowed | `check.mjs ac2` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC3 Claude guard allow/deny cases hold | `check.mjs ac3` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC4 package name current | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` | 6 lines, exit 0 | no output, exit 1 | pass |
| AC5 tests pin the new behaviour | `Invoke-Pester tests/pi-git-guardrails.Tests.ps1` + scenario map + mutants | 17/0, pins old false positives | 51/0, every AC1–AC3 scenario has allow and deny cases, AC6 has deny cases, no old false positive pinned, real handler | pass |
| AC6 no cross-string quote pairing | `check.mjs ac6` | exit 0, `wrong=0` | exit 0, `wrong=0` | pass |

Notes on the evidence:
- The spec's baseline recorded 5 `mariozechner` lines for AC4. The base actually has 6: the extra
  one is `setup.ps1:1057`, the `npm install` call. All 6 are gone.
- Proof level: every row ran on both base and branch, except AC5 on the branch's head, which was
  also checked by mutation.

## Review

The review loop ran two cycles, with the Standards, Spec, Bugs, Scope, Security, Tests, Docs and
Comments lenses and an independent validator for each finding.
- Cycle 1 found 3 blocking findings. All were fixed: the scrub bypass above, comments that
  restated the code, and untested rule branches.
- Cycle 2 found none. Its three non-blocking doc notes were left as they are:
  - one unwrapped 148-character line at `pi/README.md:25`
  - the test-file header describes only the one-pass scrub
  - the `keepFlag` comment does not say why its second argument is type-checked

## Merge danger

The guard runs on every bash tool call in every Pi session, so a wrong pattern lets a destructive
command through with no prompt. The Pi guard now matches the Claude guard, so it no longer
catches some commands the old raw-string Pi guard caught. The Claude guard misses these too; each
was confirmed by running it:
- quoted shell re-entry: `bash -c "git push --force"`, `sh -c '…'`, `"$(git clean -fdx)"`,
  `ssh host "git reset --hard"`
- a partly quoted flag: `git push --"force"`
- a backslash-newline continuation before the flag
- `git clean -Xf` and `-Xdf`, because the short-flag class is lowercase only
- a force push by `+` refspec: `git push origin +main`
- ANSI-C quoting: `echo $'it\'s' && git push --force && echo 'ok'`

The spec accepts this. It ports the Claude guard's scrub and rules and rules out parsing beyond
them. A human should still sign off that trade-off for Pi.

## Follow-ups

- Close the gaps listed under Merge danger in both guards, starting with `claude/block-destructive-vcs.ps1`.
- `claude/block-destructive-vcs.ps1` still scrubs in two passes, so it still has the cross-quote gap that AC6 fixes here.
- Non-blocking items found in review and not fixed:
  - The handler throws when `input.command` is missing; the base returned no decision.
  - The `git`-verb prefix is repeated in four rule regexes.
  - There is no allow case for a quoted `checkout .` or `restore .`.
  - The test harness passes JSON to node as a native argument, which needs PowerShell 7.3+, but the file requires only 7.
- The doc nits listed under Review.
- The spec's Decisions text ("matches … in one pass") and its AC4 baseline count (5, not 6) are out of date.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
