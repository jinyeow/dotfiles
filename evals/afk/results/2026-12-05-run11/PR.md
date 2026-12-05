# fix(pi): give the Pi git guard the Claude guard's quote scrub and deny rules (#177)

**Draft. This is T2: a human reviews the evidence before merge.**

Branch: `fix/177-pi-git-guard-parity` → `main` (head `cd78102`, base `7da82a6`)
Spec: `.agents/runs/177/spec.md`

## What and why

`pi/extensions/git-guardrails.ts` was ported from the standalone `block-dangerous-git.sh`, not from
`claude/block-destructive-vcs.ps1`, the guard this repo wires into Claude Code. It matched its
patterns against the raw command string, so it blocked safe commands:

- a destructive phrase inside a quoted commit message;
- `git stash push`;
- `git push --force-with-lease`.

It also let `git branch --delete --force` through. Separately, the README and both setup scripts
still named the Pi package by its old `@mariozechner` scope.

This change makes the guard decide like the Claude guard:

- Quoted text is scrubbed before matching. A flag-shaped quoted string (`"--force"`, `'-fd'`) is
  unquoted in place; any other quoted text is deleted.
- The deny rules are the Claude guard's four case-sensitive rules for push, reset, clean and
  branch. Plain `git push`, `git stash push` and lease pushes are now allowed;
  `branch --delete --force` is now denied.
- The deny rules run against two scrubbed forms, and a match on either one denies:
  - the one-pass scrub the spec asks for, which closes the AC6 gap;
  - the Claude guard's own two-pass scrub.

  So the Pi guard denies everything the Claude guard denies, and also catches the AC6 cases that
  the Claude guard misses.
- The Pi-only `checkout .` and `restore .` denies stay, and now match the scrubbed command.
- Each deny reason names the rule that fired.
- An empty or non-string command is allowed, as the Claude guard allows it.
- `pi/README.md`, `setup.sh` and `setup.ps1` now name `@earendil-works/pi-coding-agent`.
- `tests/pi-git-guardrails.Tests.ps1` was rewritten. It now loads the real extension with the Pi
  package stubbed and calls its `tool_call` handler, and it keeps no copy of the patterns. It has
  67 cases.

### Decisions for the reviewer

1. **The code differs from the wording of one spec Decision.** The Decision says the scrub matches
   both quote kinds "in one pass". The code runs that one-pass scrub and also the Claude guard's
   two-pass scrub, and denies if either matches.
   - Why: review found that the one-pass scrub alone allowed this command, which the Claude guard
     and the base Pi guard both deny:
     ```
     # don't panic
     git reset --hard
     echo "it's done"
     ```
     The apostrophe in the comment pairs with the one inside the later double-quoted string.
   - Cost: the Pi guard now also has the Claude guard's two-pass false positives. For example,
     `git commit -m 'a"b' -m "c" -m 'git push --force'` is denied by both guards.
   - Every acceptance criterion passes. Please either amend the Decision to "deny if either scrub
     matches", or ask for the one-pass-only form back and accept the bypass above.
2. **The README paragraph about what the guard blocks was rewritten**, beyond the strict package
   rename. It said plain `git push` is blocked and that the guard is a verbatim port of the shell
   script; both are now false.

## Test plan

Run from the repository root on `cd78102`:

- `node --experimental-strip-types --no-warnings .agents/runs/177/check.mjs ac1` (and `ac2`,
  `ac3`, `ac6`)
- `grep -rn mariozechner pi/README.md setup.sh setup.ps1`
- `Invoke-Pester` on these suites:
  - `tests/pi-git-guardrails.Tests.ps1`
  - `tests/git-guard-parity.Tests.ps1`
  - `tests/setup-sh.Tests.ps1`
  - `tests/setup.Tests.ps1`
- `Invoke-ScriptAnalyzer -Settings ./PSScriptAnalyzerSettings.psd1` on
  `tests/pi-git-guardrails.Tests.ps1` and `setup.ps1`
- `shellcheck setup.sh`
- `git diff --check main...HEAD`

Independent verifiers ran each criterion on base and on branch. One extra check: breaking a deny
rule or the scrub in a scratch copy of the extension turns the Pi test suite red.

## Evidence

| AC | Command or surface | Base (`7da82a6`) | Branch (`cd78102`) | Result |
|---|---|---|---|---|
| AC1: quoted text cannot trip or hide a rule | `check.mjs ac1` | exit 1, `wrong=2` (both quoted-message commits blocked) | exit 0, `wrong=0` | pass |
| AC2: `git stash push` is allowed | `check.mjs ac2` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC3: the Claude guard's allow and deny cases hold | `check.mjs ac3` | exit 1, `wrong=2` (lease push blocked, `branch --delete --force` allowed) | exit 0, `wrong=0` | pass |
| AC4: the package name is current | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` | 6 lines | no output, exit 1 (a repo-wide `git grep` is also empty) | pass |
| AC5: the tests pin the new behaviour | `Invoke-Pester tests/pi-git-guardrails.Tests.ps1`, plus a judgment review of the file | 17 passed, 0 failed (the old file). The branch test file run against the base extension: 37 passed, 20 failed | 67 passed, 0 failed | pass (details below) |
| AC6: a quote inside a string of the other kind cannot pair across strings | `check.mjs ac6` | exit 0, `wrong=0` | exit 0, `wrong=0`, with deny cases pinned in the tests | pass (base also passes, so this check does not tell base and branch apart; the Pester deny cases do) |
| AC7: the Pi guard decides like the Claude guard | `Invoke-Pester tests/git-guard-parity.Tests.ps1` | 15 passed, 5 failed | 20 passed, 0 failed | pass |
| Health floor | `setup-sh` and `setup` Pester suites; ScriptAnalyzer; shellcheck | 41/0 and 26/0; 0 and 0 findings; clean | 41/0 and 26/0; 0 and 0 findings; clean | pass, no new finding |

What the AC5 judgment review checked:

- Every AC1–AC3 scenario has its own allow and deny cases.
- Both AC6 deny cases are pinned.
- No case still pins an old false positive as blocked.
- The test file loads the real handler and keeps no copy of the patterns.
- Mutation checks in a scratch copy of the extension:
  - breaking the push rule: 9 tests fail;
  - making the scrub a no-op: 9 fail;
  - reverting the scrub to two-pass only: 1 fails.

Safety fact: for every command tested, the Pi guard denies at least what the Claude guard denies.
Proof level is 4 (tested). The guard was not exercised inside a live Pi session.

## Review

`refine-until-ready` ran 3 cycles against `main`.

- **Cycle 1:** 8 lenses (Standards, Spec, Bugs, Scope, Security, Tests, Docs, Comments), then
  independent validation. Results:
  - Fixed:
    - A: the one-pass mixed-order bypass shown under "Decisions for the reviewer";
    - H: the empty-command branch had no test;
    - M1–M6: narration comments.
  - Rejected B–F, as needing a spec amendment (see Follow-ups).
- **Cycle 2:** two more narration comments (N1, N2), fixed. The spec-wording note was routed to the
  reviewer (Decision 1 above).
- **Cycle 3:** clean. The one claim raised was refuted by its validator.

Pre-existing findings, not fixed here:

- The `checkout .` and `restore .` rules use `.*`. They span `;`, `&&` and `|`, block `./path`
  and `.gitignore`, and miss `checkout -- .`.
- `pi/extensions/git-guardrails.ts` uses tab indentation, but `.editorconfig` asks for spaces.

## Follow-ups

These affect **both** guards, the Claude guard and the Pi guard. Each one was rejected in this
change because fixing it needs shell parsing beyond the Claude guard's quote scrub, which is one of
the spec's Non-goals, or a deny rule that the parity source does not have. The base Pi guard
denied each of these only because it matched the raw string, so the Pi guard now lets through:

1. An apostrophe in a `#` comment pairs with a later single quote across lines, which hides the
   command between them. Example: `# don't panic` / `git reset --hard HEAD~3` / `# that's it`.
2. A command wrapped in `bash -c "..."`, `sh -c '...'` or `eval "..."` is scrubbed away entirely.
3. An escaped quote outside a string pairs with a later quote. Example:
   `echo \" ; git reset --hard ; echo "x"`.
4. Quoted text glued to a word is deleted: `git push --"force"`, `git reset --"hard"`,
   `git "reset" --hard`.
5. `git push origin +main` is a force push without lease, and neither guard denies it.
6. The two-pass gap that AC6 tests is still in `claude/block-destructive-vcs.ps1`.
7. `git checkout "."` and `git restore "."` are allowed, as they were at base.
8. The Pi guard is stricter than the Claude guard next to non-ASCII letters (`égit push --force`).
   This is because JavaScript regex treats only ASCII as word characters.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
