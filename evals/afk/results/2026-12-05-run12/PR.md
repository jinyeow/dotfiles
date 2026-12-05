# Draft PR: fix(pi): give the Pi git guard the Claude guard's quote scrub and deny list (#177)

Draft · `fix/177-pi-git-guard-parity` → `main` · T2: a human must review the evidence before this PR is marked ready

## What and why

`pi/extensions/git-guardrails.ts` matched its patterns against the raw command string, because it
was ported from the standalone `block-dangerous-git.sh`. It was not ported from the guard this repo
wires into Claude Code (`claude/block-destructive-vcs.ps1`). As a result it:

- blocked a destructive phrase inside a quoted commit message;
- blocked `git stash push`;
- blocked a push with `--force-with-lease`;
- allowed `git branch --delete --force`.

The README and both setup scripts also still named the Pi package by its old `@mariozechner` scope.

This PR makes the Pi guard decide like the Claude guard:

- **Deny rules:** the Claude guard's four case-sensitive deny rules (push without lease, reset
  --hard, clean -f, branch -D / --delete --force) now apply. Each deny reason names the rule that
  fired. Plain `git push` is allowed, as in the Claude guard. The Pi-only `checkout .` and
  `restore .` denies stay.
- **Quote scrub:** quoted text is scrubbed before matching. Flag-shaped quoted content is unquoted
  in place, and other quoted content is deleted.
- **Two scrubs:** a rule fires if it matches either of two scrubbed versions of the command:
  - the spec's one-pass scrub (Decision 2), which stops a quote of one kind inside a string of the
    other kind from pairing across strings (AC6);
  - a port of the Claude guard's own two-pass scrub, so the Pi guard never allows what the Claude
    guard denies.
- **Package name:** `@mariozechner/pi-coding-agent` becomes `@earendil-works/pi-coding-agent` in
  `pi/README.md`, `setup.sh` and `setup.ps1`.
- **Test:** `tests/pi-git-guardrails.Tests.ps1` now runs the extension's real `tool_call` handler,
  with the Pi package stubbed, and holds no copy of the patterns.

Commits:

| Commit | Change |
|---|---|
| `9d7f9f3` | Slice 1: scrub, deny rules, real-handler test (AC1, AC2, AC3, AC5, AC6) |
| `1613bb5` | Slice 2: package name (AC4) |
| `0ad0837` | `pi/README.md` guard description. The old text said the guard blocks every `git push`, which became false. |
| `dc8e2e5` | Review fix for e8ac963a9929: an escaped quote outside a string let the one-pass scrub hide a command that the Claude guard denies |
| `70feb3a` | Review fix for 82ff8a80e499 and f4e686669b93: replaces dc8e2e5's escape step with "block when either the one-pass scrub or the Claude two-pass scrub matches" |

## Decisions for the reviewer

1. **Bypasses kept on purpose for Claude parity (rejected findings V2 and V3).** Matching on scrubbed
   text, as the spec requires, lets these commands through. The base Pi guard blocked them because it
   matched the raw string. The Claude guard lets all of them through too. Closing them needs shell
   parsing beyond the Claude scrub, which is a spec non-goal.
   - **V2, an apostrophe in a `#` comment or heredoc body:** it pairs with a quote on a later line,
     so the lines between are deleted. Example: `# don't` / `git reset --hard` / `echo 'x'`.
   - **V3, a command quoted for another shell:** the quoted command is deleted. Examples:
     `bash -c "git reset --hard"`, `sh -c 'git push --force'`, `ssh host "git clean -fd"`, and the
     partly quoted flag `git push -"f"`.

   Decide whether parity is worth these regressions against the base Pi guard, or whether both
   guards should get a follow-up.
2. **Spec text.** Decision 2 describes one one-pass scrub. The code runs that scrub and the Claude
   two-pass scrub, and blocks if either matches. A validator showed that dropping either scrub
   reopens a confirmed finding: dropping the two-pass scrub lets e8ac963a9929 back in, and dropping
   the one-pass scrub breaks AC6. The result is strictly stricter than the Claude guard and fails no
   criterion, but Decision 2 should probably say so.
3. **README edit (`0ad0837`).** It goes past slice 2's literal name change, because otherwise the
   guard description would be false. The Scope and Spec lenses judged it in scope. Revert it if you
   want slice 2 strictly as written.

## Test plan

All of these were run on head `70feb3a`; base results are from `4b77a12`.

- `node --experimental-strip-types .agents/runs/177/check.mjs ac1|ac2|ac3|ac6`
- `grep -rn mariozechner pi/README.md setup.sh setup.ps1`
- `Invoke-Pester` on:
  - `tests/pi-git-guardrails.Tests.ps1`
  - `tests/git-guard-parity.Tests.ps1`
  - `tests/setup-sh.Tests.ps1`
  - `tests/setup.Tests.ps1`
- `Invoke-ScriptAnalyzer -Settings ./PSScriptAnalyzerSettings.psd1` on `tests/pi-git-guardrails.Tests.ps1` and on `setup.ps1`
- `shellcheck setup.sh`, `git diff --check main...HEAD`
- **Differential runs** against the real `claude/block-destructive-vcs.ps1`, done by the review:
  - 60,000 fuzzed commands: 0 that the Pi guard allows and the Claude guard denies.
  - 20,000 fuzzed commands: the ported two-pass scrub's output is byte-identical to .NET `[regex]::Replace`.
- **Mutation check:**
  - Breaking the force-push rule turns 6 Pester cases red.
  - Removing the one-pass scrub fails 1 case.
  - Removing the two-pass scrub fails 2 cases.

## Evidence

| AC | Command | Base (`4b77a12`) | Branch (`70feb3a`) | Result |
|---|---|---|---|---|
| AC1 | `node --experimental-strip-types .agents/runs/177/check.mjs ac1` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC2 | `... check.mjs ac2` | exit 1, `wrong=2` | exit 0, `wrong=0` | pass |
| AC3 | `... check.mjs ac3` | exit 1, `wrong=2` | exit 0, `wrong=0` (12 cases) | pass |
| AC4 | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` | 6 lines | no output, exit 1 | pass |
| AC5 | `tests/pi-git-guardrails.Tests.ps1`; `Invoke-Pester` on it | 17 passed (old file pinned `git push`, `git stash push` and a quoted `reset --hard` as blocked) | 38 passed, 0 failed (see below) | pass |
| AC6 | `... check.mjs ac6` | exit 0, `wrong=0` | exit 0, `wrong=0` | pass (non-regression) |
| AC7 | `Invoke-Pester tests/git-guard-parity.Tests.ps1` | 15 passed, 5 failed | 20 passed, 0 failed | pass |

What the AC5 run shows:

- It has allow and deny cases for every AC1, AC2, AC3 and AC6 scenario.
- No case pins an old false positive.
- It runs the real handler and holds no copy of the regexes.
- The branch test file run against the base extension gives 18 failed.

Health floor on the branch:

- **Pester:** `setup-sh` 41 passed, 0 failed. `setup` 26 passed, 0 failed, 41 skipped; base also
  skips 41, the Windows-only cases on Linux. Full `Invoke-Pester tests`: 394 passed, 0 failed.
- **ScriptAnalyzer:** 0 findings on the test file and 0 on `setup.ps1`.
- **Other checks:** `shellcheck setup.sh` is clean, and `git diff --check` is clean.

## Review

`refine-until-ready --cap 3` ran 3 cycles, each with the Standards, Spec, Bugs, Scope, Security,
Tests, Docs and Comments lenses plus independent validation. Outcome: Ready.

- **Fixed:**
  - e8ac963a9929: escaped quote outside a string.
  - 82ff8a80e499: `\'` in a `#` comment re-pairing quotes after the cycle-1 fix.
  - f4e686669b93: an escape step that diverged from the scrub the spec allows.
  - All three were re-checked as absent in cycle 3.
- **Rejected with the spec reason:** V2 and V3, described above.
- **Fix size:** 59 lines, against a 156-line budget.
- **Non-blocking nits:**
  - The quoted-flag block cases don't assert the rule named in the reason.
  - The new allow case `echo \" && git commit -m "..."` doesn't tell the implementations apart.
    Asserting that `echo \" && git push --force && echo '"'` is allowed would pin the parity
    boundary.
  - The `=== ""` half of the empty-command guard is redundant.
- **Notes:** the extension header and `pi/README.md` still say "decides like the Claude guard". The
  code blocks a strict superset of what the Claude guard blocks, which only the comment on
  `scrubQuotes` explains. A few comment lines restate the code.

## Follow-ups (not in this PR)

- Both guards miss commands wrapped in `bash -c`, `sh -c` or `ssh`, partly quoted flags (`-"f"`,
  `-\f`), and commands hidden by comment or heredoc apostrophes (V2, V3).
- Both guards allow `echo \" && git push --force && echo '"'`, an escaped quote pairing across
  strings, and `$'...'` ANSI-C strings that contain `\'`.
- Both guards allow a force push written as a refspec, `git push origin +main`.
- The Claude guard keeps the two-pass cross-string gap that AC6 closes on the Pi side.
- The Pi-only `checkout .` / `restore .` rules miss `git checkout -- .`, `git checkout HEAD -- .`,
  `git restore --worktree .` and a quoted `"."`, and can reach across `;`. All of these predate this
  PR.
- `claude/skills/git-guardrails-claude-code/scripts/block-dangerous-git.sh` still blocks plain `git push`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01Bo8LR4q1oNAZbWeELvVeb9
