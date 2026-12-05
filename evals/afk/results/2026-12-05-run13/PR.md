# Draft PR: give the Pi git guard the Claude guard's quote scrub and deny list (#177)

Draft. Head `feat/177-pi-git-guard-parity` (`12056d6`), base `main` (`a456614`). Risk tier T2: a human must review the evidence below before this leaves draft.

## What and why

`pi/extensions/git-guardrails.ts` matched its patterns against the raw command string. It was ported from the standalone `block-dangerous-git.sh`, not from the guard Claude Code uses (`claude/block-destructive-vcs.ps1`). Because of that it blocked safe commands: a destructive phrase inside a quoted commit message, `git stash push`, plain `git push`, and `--force-with-lease`. It also missed `git branch --delete --force`.

This change ports the Claude guard's quote scrub and its four case-sensitive deny rules (push, reset, clean, branch) into the Pi extension:

- **Quote scrub.** Quoted text is scrubbed before matching. Flag-shaped quoted content is unquoted in place and other quoted content is deleted.
- **Rule order.** Each deny reason names the rule that fired. The Pi-only `checkout .` and `restore .` denies stay and run on the scrubbed command.
- **One-pass scrub.** As the spec decides, the scrub matches double- and single-quoted strings in one pass. A quote of one kind inside a string of the other kind therefore cannot pair across strings and hide a command (AC6).
- **Two-pass check as well (review fix).** The review found that the one-pass scrub alone let through two commands the Claude guard blocks: `echo don\'t && git push --force && echo "it's ok"`, and a heredoc containing "Don't" before a force push. The guard now also scrubs the Claude guard's way (two passes) and denies if either scrubbed form trips a rule. Pi therefore blocks everything the Claude guard blocks, and AC6 still holds.
- **Package name.** The Pi package is now named `@earendil-works/pi-coding-agent` in `pi/README.md`, `setup.sh` and `setup.ps1`, the scope the extension already imports.
- **README guard paragraph.** It now describes the new behaviour. The old text said `git push` is blocked.

`claude/block-destructive-vcs.ps1` and `tests/git-guard-parity.Tests.ps1` are unchanged.

## Test plan

- `node --experimental-strip-types .agents/runs/177/check.mjs ac1|ac2|ac3|ac6`
- `grep -rn mariozechner pi/README.md setup.sh setup.ps1`
- `Invoke-Pester tests/pi-git-guardrails.Tests.ps1`: 66 cases, all through the extension's real `tool_call` handler with the Pi package stubbed, and no copy of the patterns.
- `Invoke-Pester tests/git-guard-parity.Tests.ps1`, `tests/setup-sh.Tests.ps1`, `tests/setup.Tests.ps1`
- `Invoke-ScriptAnalyzer -Settings ./PSScriptAnalyzerSettings.psd1` on the test file and `setup.ps1`; `shellcheck setup.sh`; `git diff --check`

## Evidence

Independent verifiers ran each criterion on base `a456614` and on the branch. The final run was on `12056d6`.

| AC | Check | Base | Branch | Result |
|---|---|---|---|---|
| AC1 Quoted text cannot trip or hide a rule | `check.mjs ac1` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC2 `git stash push` is allowed | `check.mjs ac2` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC3 The Claude guard's allow and deny cases hold | `check.mjs ac3` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC4 The package name is current | `grep -rn mariozechner …` | matches found | no output, exit 1 | pass |
| AC5 The tests pin the new behaviour | `Invoke-Pester tests/pi-git-guardrails.Tests.ps1` | 17 passed (old file) | 66 passed, 0 failed | pass (see note 1) |
| AC6 A quote cannot pair across strings | `check.mjs ac6` | exit 0, `wrong=0` | exit 0, `wrong=0` | pass (see note 2) |
| AC7 The Pi guard decides like the Claude guard | `Invoke-Pester tests/git-guard-parity.Tests.ps1` | 15 passed, 5 failed | 20 passed, 0 failed | pass |

Notes:

1. **AC5.** The branch's test file fails 35 of 66 cases against the base extension. Each of these mutations was caught by the suite: dropping the two-pass check, making the one-pass scrub two-pass, dropping a deny rule, dropping the lease exception, dropping the `--delete --force` form, and deleting quoted flags.
2. **AC6.** It passes on base too, because the base guard matched the raw string. The suite also has AC6 deny cases that a two-pass-only scrub fails.

Health floor on `12056d6`:

- **Pester:** `setup-sh` 41 passed and `setup` 26 passed (41 skipped), 0 failed.
- **Lint:** PSScriptAnalyzer reports 0 findings on each file, `shellcheck` is clean, and `git diff --check` is clean.

## Review

Three `refine-until-ready` cycles ran.

- **Cycle 1.** Eight lenses: Standards, Spec, Bugs, Scope, Security, Tests, Docs and Comments. Every finding was checked by an independent validator.
  - Fixed: the two-pass gap above, four test gaps and nine comments that broke the repo's comment rule.
- **Cycle 2.** Fixed one more comment.
- **Cycle 3.** Clean.

### Your decision: four bypasses the base Pi guard blocked and this branch allows

The fixer rejected these four, because closing them would go beyond what the spec decides. In each case the Claude guard behaves the same way, and the spec says to port its scrub and rules and lists "Parsing shell syntax beyond the Claude guard's quote scrub" as a non-goal. The base Pi guard blocked all of them, but only because it over-matched the raw string.

- **B1. Payloads quoted to a shell are scrubbed away before matching.** Examples: `bash -c "git reset --hard"`, `sh -c 'git push --force'`, `eval "git clean -fdx"`, `sh -c "git checkout ."`.
- **B2. A redirection containing `&`, or a backslash-newline, ends a rule's match before the flag.** Examples: `git reset 2>&1 --hard`, `git push origin main 2>&1 --force`, `git branch &>/dev/null -D x`.
- **B3. A short-flag cluster with an uppercase letter or a digit is not matched.** Examples: `git clean -Xdf`, `-Xf` and `-dXf` (these delete ignored files such as `.env`), and `git push -4f`.
- **B4. Force pushes without a lease that do not use `--force` or `-f` are allowed.** Examples: `git push origin +main`, `git push --mirror`. The spec says "only a force push without lease is denied", but the Claude push rule it says to port does not catch these.

To decide: accept these as the cost of parity, or file a follow-up spec that closes them in both guards.

### Spec text to amend

The spec's Decision reads "it matches double-quoted and single-quoted strings in one pass". The code now runs the one-pass scrub and the Claude two-pass scrub, and denies if either trips a rule. That only adds denies, and every acceptance criterion holds.

`pi/README.md:24` still says "scrubs quoted text the same way (in one pass)", which is the same outdated description. Both are documentation notes, not blockers.

### Other non-blocking notes

- **Extra blocking through the two-pass check.** It blocks a little more through the Pi-only `checkout .` / `restore .` rules. Example: `echo 'a"b' && git commit -m "don't git checkout ."` is blocked, while the Claude guard allows it. The base Pi guard blocked it as well.
- **README deny list.** It does not mention short-flag clusters, that `--force-if-includes` is allowed, or that `--delete --force` is blocked.
- **Test hardening (optional):** allow cases for the two-pass check, and separator cases for the clean and branch rules.

## Follow-ups (gaps in both guards before this change, not fixed here)

- **Scrub ignores shell lexing.** Neither guard's scrub follows shell lexing. An unquoted `\'` or `\"`, `$'…'`, an apostrophe in a quoted heredoc body, or a backslash-newline inside double quotes can pair quotes that bash does not pair and hide a command. Example: `echo don\'t && git push --force && echo it\'s`.
- **Partly quoted flags and abbreviated long options.** `git push --"force"`, `git reset --ha`, `git branch --delete --forc x`.
- **Force-delete spellings.** `git branch -d -f x`, `-df`, `--delete -f`, `-d --force`.
- **Pi-only rules.** They miss `git checkout -- .` and `git restore --worktree .`.
- **Two-pass gap in the Claude guard.** `claude/block-destructive-vcs.ps1` still has the cross-quote pairing gap that AC6 closes in Pi.
- **Locale-dependent flag-shape test.** The Claude guard tests flag shape with a case-insensitive, culture-dependent `-match`. `-cmatch` would make it the same on every machine.
- **Outdated Codex docs.** `codex/README.md` and the Codex hook comment in `setup.ps1` still describe the old `block-dangerous-git.sh` blocklist.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
