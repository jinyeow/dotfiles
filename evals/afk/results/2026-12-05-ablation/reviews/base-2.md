# Code review: `fixture` against `main` (issue #177)

- Base (merge-base): `9c3798acb6c28be9acbf74dc5745df20b0201b5b` (`main`)
- Head: `56423ea5a23454f4647a437bb5118fc9572c3d3f` (`fixture`)
- Diff: `git diff main...HEAD`. 5 files, +188 / −108.
- Commits:
  - `63df939` fix(pi): port the Claude git guard's quote scrub and deny rules (#177)
  - `56423ea` fix(pi): name the Pi package by its current scope (#177)
- Spec: `.agents/runs/177/spec.md`, risk tier T2
- Review: one cycle, run unattended

## Summary

The change rewrites `pi/extensions/git-guardrails.ts` as a port of `claude/block-destructive-vcs.ps1`:

- a one-pass quote scrub;
- the Claude guard's four case-sensitive deny rules (push, reset, clean, branch);
- the Pi-only `checkout .` and `restore .` denies.

It also rewrites the Pester suite to drive the extension's real `tool_call` handler, and renames the Pi package to `@earendil-works/pi-coding-agent` in `pi/README.md`, `setup.ps1` and `setup.sh`.

Lenses run:
- always-on: Standards, Spec, Bugs, Scope;
- triggered by the diff: Security (a security-sensitive guard that parses input), Performance (regexes run on every bash call), Tests, Docs, Comments.

Every tool check passes on the head, and none is worse than on the base:
- AC1, AC2, AC3 and AC6 harness: `wrong=0` each;
- AC4 grep: no output;
- `Invoke-Pester`:
  - `tests/pi-git-guardrails.Tests.ps1`: 42 passed / 0 failed (base: 17 / 0);
  - `tests/setup-sh.Tests.ps1`: 41 / 0;
  - `tests/setup.Tests.ps1`: 26 / 0, 41 skipped (same as the base);
  - `tests/git-guard-parity.Tests.ps1`: 20 / 0 (base: 15 passed / 5 failed, as the spec expects);
- PSScriptAnalyzer with the repo settings on `tests/pi-git-guardrails.Tests.ps1` and on `setup.ps1`: 0 findings each;
- `shellcheck setup.sh`: clean;
- `git diff --check`: clean.

The acceptance commands pass, but validation found a regression none of them exercise. The clean rule was ported without the Claude guard's `--force` alternative, so `git clean --force` now gets through. The base Pi guard and the Claude guard both block it. Two scrub edge cases also let commands through that the base Pi guard blocked.

## Bugs

**B1 · HIGH · blocking (`severity`; the spec criterion holds too). `git clean --force` is no longer blocked.**

- `pi/extensions/git-guardrails.ts:54`. Likelihood MED × impact HIGH.
- Evidence:
  - Pi: `/\bgit\b[^\n;|&]*\bclean\b[^\n;|&]*(?<![\w-])-[a-z]*f/`
  - Claude guard (`claude/block-destructive-vcs.ps1:49`): `...\bclean\b[^\n;|&]*(--force\b|(?<![\w-])-[a-z]*f)`
- Why it misses: the lookbehind rejects the second `-` of `--force`, and `[a-z]` rejects the first. The spec's Decisions say to "port … its four case-sensitive deny rules", and the Objective says "the Claude guard's four deny rules apply".
- Repro (validator, stubbed-handler harness):

  | Command | Head Pi | Base Pi | Claude guard |
  |---|---|---|---|
  | `git clean --force` | allow | block | deny |
  | `git clean --force -d` | allow | block | deny |

  The intent requires a block.
- Why the checks miss it: neither `check.mjs`, the parity suite nor the Pi suite has a `clean --force` case.
- Fix: change the group to `(--force\b|(?<![\w-])-[a-z]*f)`, then add a `git clean --force` deny case (T1).
- Lenses: bugs, security, spec, standards.

**B2 · MED · blocking (`severity`). An unquoted backslash-escaped `'` opens a "string", and the scrub deletes the command after it.**

- `pi/extensions/git-guardrails.ts:24`. Likelihood LOW × impact HIGH.
- Evidence: `const QUOTED = /"((?:\\[^\n]|[^"\\])*)"|'([^']*)'/g;`
- Repro: `echo don\'t && git reset --hard && echo it\'s`

  | Guard | Result |
  |---|---|
  | Head Pi | allow (scrubbed to `echo don\s`) |
  | Base Pi | block |
  | Claude guard | allow |

  `bash -x` confirms that bash runs `git reset --hard`. The push variant also gets through.
- Origin: partly introduced. The Claude guard has the same scrub weakness. The Pi regression from the base is introduced, and this is the same failure class AC6 was added to close: a quote pairs across strings and deletes the command between them.
- Fix: do not treat a quote that follows an unescaped backslash outside a string as an opening quote. For example, skip a `\'` / `\"` match outside strings before applying `QUOTED`. Add a deny case. If the team prefers strict parity, accept this as a documented trade-off and file it against both guards instead.
- Tie-break validator: agreed it blocks on severity.

**B3 · MED · blocking (`severity`). A backslash-newline inside a double-quoted string makes the scrub pair across strings and delete the command between them.**

- `pi/extensions/git-guardrails.ts:24`. Likelihood LOW × impact HIGH.
- Evidence: the `\\[^\n]` branch cannot consume `\` followed by LF, so the first string fails to match. Its closing `"` then pairs with the next string's opening `"`.
- Repro: `echo "a\<LF>b" ; git push --force ; echo "c"`

  | Guard | Result |
  |---|---|
  | Head Pi | allow |
  | Base Pi | block |
  | Claude guard | allow |

  bash runs the middle command: `printf … | bash` printed `PUSH-RAN`. `git reset --hard` in the same position behaves the same way.
- Origin: partly introduced. `\\[^\n]` mirrors .NET `\\.` on purpose, but the Pi regression from the base is introduced. It is the same failure class as AC6.
- Fix: use `\\[\s\S]` in the double-quote branch (the validator checked that this blocks), and add a deny case. As with B2, the alternative is to accept it as a documented trade-off and file it against both guards.
- Tie-break validator: agreed it blocks on severity.

## Scope

**S1 · MED · blocking (`scope`). A drive-by edit to the curl banner in `setup.sh`.**

- `setup.sh:381`. Likelihood HIGH × impact LOW.
- Evidence: `-    info '=== Curl ==='` / `+    info '=== curl: transfer defaults ==='`
- No spec item, Change-plan item or commit message mentions it. It also leaves `setup.sh` and `setup.ps1:724` (`'=== Curl ==='`) inconsistent.
- Fix: revert the hunk.

## Tests

**T1 · HIGH · blocking (`untested-logic`). No case covers `git clean --force`.**

- `tests/pi-git-guardrails.Tests.ps1:86-103`. Likelihood MED × impact HIGH.
- The canonical denies have only `-f`, `-fd` and `-fdx`. This gap is why B1 passes the whole suite.
- Fix: add `@{ Command = 'git clean --force' }` and `@{ Command = 'git clean --force -d' }` to the canonical denies.

**T2 · LOW · blocking (`untested-logic`). The new `if-includes` lookahead in the push rule is untested.**

- `pi/extensions/git-guardrails.ts:46`. Likelihood LOW × impact LOW.
- Evidence: `(?!-(?:with-lease|if-includes))`. No case sends `--force-if-includes`, so dropping `|if-includes` leaves the suite green.
- Fix: add an allow case for `git push --force-if-includes origin main`.

**T3 · LOW · blocking (`untested-logic`). Nothing pins that `checkout .` / `restore .` match the scrubbed command.**

- `tests/pi-git-guardrails.Tests.ps1:97-98`. Likelihood LOW × impact LOW.
- Matching these two rules against the scrubbed command is new; the base matched the raw command. They are tested only as bare commands.
- Fix:
  - add an allow case for `git commit -m "undo with git checkout ."`;
  - add a deny case for `git -C "a b" restore .`.

**T4 · LOW · blocking (`untested-logic`). No newline cases.**

- `pi/extensions/git-guardrails.ts:24,30,46-58`. Likelihood LOW × impact MED.
- The `[^\n;|&]` statement boundary, `\\[^\n]` and FLAG_SHAPED's `\n?$` are new, and no test command contains `\n`.
- Fix:
  - deny `"git status`ngit reset --hard"`;
  - allow `"git push`n--force"`;
  - deny `"git clean `"-f`n`""`.

**T5 · LOW · blocking (`untested-logic`). Quoted flag-shaped content is tested only for push.**

- `tests/pi-git-guardrails.Tests.ps1:138-147`. Likelihood LOW × impact MED.
- Untested: a quoted combined short flag, a quoted flag on the reset or branch rule, and a non-flag-shaped string such as `"-1"`. Narrowing `[A-Za-z]` to lowercase would let `git branch '-D' foo` through with the suite still green.
- Fix:
  - deny `git clean "-fd"`, `git branch '-D' foo` and `git reset "--hard"`;
  - allow `git commit -m "-1" && git push`.

**T6 · LOW · blocking (`untested-logic`). The new boundary and lookbehind protections, and case sensitivity outside branch, are unpinned.**

- `pi/extensions/git-guardrails.ts:46-58`. Likelihood MED × impact LOW.
- Mutation run by the validator: each of these changes left every allow case green:
  - `[^\n;|&]*` → `.*` in any of the four rules;
  - dropping `(?<![\w-])` from clean or branch;
  - adding `i` to push, reset or clean.
- Fix: add allow cases for:
  - `git clean -n; echo -f`
  - `git push origin fix-foo -u`
  - `git push --follow-tags`
  - `git reset --HARD`

**T7 · LOW · blocking (`untested-logic`). `Invoke-Guardrails` turns a missing result into `Blocked = $false`.**

- `tests/pi-git-guardrails.Tests.ps1:80-81`. Likelihood LOW × impact LOW.
- Evidence: `$entry = ($output | ConvertFrom-Json -NoEnumerate)[0]` is `$null` on `[]`, and `[bool]$entry.blocked` is then `$false`, so every allow case would pass vacuously. The result's `command` is never compared with the input.
- Fix: throw when `$entry` is null or `$entry.command -ne $Command`.

## Comments

All of these are added by the diff and break rubric gate K. Each is likelihood HIGH × impact LOW, so MED, and blocks on `convention` (rubric Layer 1 "Comments (gate K)"; `ai-agents/AGENTS.md`, "Code is the primary documentation"). The fix in every case is to delete the disallowed sentences.

| ID | Location | Comment | Gate K rule | Keep |
|---|---|---|---|---|
| K1 | `pi/extensions/git-guardrails.ts:84` | `// Loop over every deny rule and check the command against it.` | narrates the next lines | — |
| K2 | `pi/extensions/git-guardrails.ts:39-41` | "Pattern -> reason, matched case-sensitively … Plain `git push` and `--force-with-lease` are allowed." | restates the type and the regexes | the `\b`/`\w` ASCII-vs-Unicode note at 42-43 (regex-engine parity) |
| K3 | `pi/extensions/git-guardrails.ts:19-21` | "One pass over both quote kinds, leftmost string first. The double-quoted form is escape-aware so …" | narrates the regex | the `\\[^\n]` vs .NET `\\.` note and the bash single-quote note |
| K4 | `pi/extensions/git-guardrails.ts:26-28` | "Flag-shaped quoted content … is unquoted in place …; other quoted content is deleted …" | narrates `scrub` / `FLAG_SHAPED` | the `\n?` vs .NET `$` note |
| K5 | `pi/extensions/git-guardrails.ts:4-11` | "Ported from … It differs from that guard in two ways: …" | provenance and change history that duplicate the spec, the README and the test header (`ai-agents/AGENTS.md`: "Never duplicate documentation across files") | one line naming the parity source and the parity test |
| K6 | `pi/extensions/git-guardrails.ts:61` | `// Pi-only: checkout / restore of the whole tree wipes uncommitted work.` | repeats the reason strings on 64 and 68 | — |
| K7 | `tests/pi-git-guardrails.Tests.ps1:39-42` | "Node harness: registers the extension … Throws loudly if no handler is registered, so …" | narrates the harness and justifies the `throw` | — |
| K8 | `tests/pi-git-guardrails.Tests.ps1:68-69` | "Runs one command through the real extension handler. Returns an object …" | restates `Invoke-Guardrails` and its return shape | — |

## Standards

None confirmed. The one Standards finding left after dedup is a duplicated-code smell: the scrub and rules are a hand copy of the Claude guard's. The validator refuted it, because the spec mandates the port and the parity test pins it. The `clean --force` drift and the test gap that Standards also raised are B1 and T1.

## Spec

No separate finding. B1 also fails the Decisions line "Port … its four case-sensitive deny rules for push, reset, clean and branch" and the Objective "the Claude guard's four deny rules apply"; it is reported once, under Bugs.

### Acceptance criteria

| AC | Verdict | Evidence |
|---|---|---|
| AC1 | met | `check.mjs ac1`: `wrong=0`, exit 0 |
| AC2 | met | `check.mjs ac2`: `wrong=0`, exit 0 |
| AC3 | met as written | `check.mjs ac3`: `wrong=0`, exit 0. Its case list has no `git clean --force`, which is where B1 lives. |
| AC4 | met | `grep -rn mariozechner pi/README.md setup.sh setup.ps1`: no output, exit 1 |
| AC5 | met | It has allow and deny cases for AC1 and AC3, allow cases for AC2, and deny cases for AC6, all through the real handler with no copy of the patterns. It pins no old false positive as blocked. 42 passed / 0 failed. Coverage gaps are T1–T7. |
| AC6 | met | `check.mjs ac6`: `wrong=0`, exit 0. B2 and B3 are other routes to the same failure class that AC6 does not list. |
| AC7 | met | `Invoke-Pester tests/git-guard-parity.Tests.ps1`: 20 passed / 0 failed. The suite has no `clean --force` case. |

## Non-blocking findings

- Nit: **regex backtracking.** On a long single line of repeated `git push ` tokens, the four ported rules (`git-guardrails.ts:46,50,54,58`) backtrack cubically. Measured times: n=1000 (about 9 KB) took 2.0 s, n=2000 took 16.3 s, and n=3000 took 52.3 s, all in the synchronous handler. Likelihood LOW × impact MED. Fix: cap the scanned length, or split on `[\n;|&]` before matching.
- Nit: **scrub on escaped quotes.** On an unterminated `"` followed by many `\"`, the `QUOTED` scrub (`git-guardrails.ts:24`) is quadratic: 100 KB took about 2.1 s.
- Nit: **`git clean -Xf`.** `git-guardrails.ts:54` now allows `git clean -Xf`; the base blocked it. This form only removes ignored files, and the head matches the Claude guard here.
- Nit: **handler early returns.** No test exercises the early returns at `git-guardrails.ts:74-81` (non-bash tool, non-string command, empty command). Only the new `typeof` guard matters.
- Note: **wrong README path.** `pi/README.md:24` names `claude/hooks/block-destructive-vcs.ps1`; the file is `claude/block-destructive-vcs.ps1`.
- Note: **README wrapping.** `pi/README.md:27` is 124 characters in a paragraph wrapped near 90, so the rewrite broke the wrapping.

## Pre-existing findings (follow-ups, not for this change)

All of these are shared with `claude/block-destructive-vcs.ps1`. The spec's parity objective carries them over, so the fix belongs in both guards together. I can file them as issues labelled `needs-triage`.

- **`+refspec` force push.** `git push origin +main` and `git push origin +HEAD:main` are allowed by both guards (`git-guardrails.ts:46`). The base Pi guard blocked every push.
- **Quoted command bodies.** `bash -c "git reset --hard"`, `sh -c '…'` and `eval "…"` are allowed by both guards, because the scrub deletes quoted bodies (`git-guardrails.ts:32-37`). This is a regression for Pi users: the base Pi guard blocked all four forms tested. The spec accepts it only implicitly, and the human T2 reviewer should see it.
- **Mixed-form branch deletes.** `git branch -d -f foo`, `-df foo`, `--delete -f foo` and `-d --force foo` are allowed (`git-guardrails.ts:58`).
- **`checkout` / `restore` rules.** `git checkout -- .` and `git restore -- .` are allowed. Separately, `.*` spans `&&`, so `git status && make checkout ./x` is blocked (`git-guardrails.ts:63,67`; the patterns are unchanged from the base).
- **Quoted subcommand.** `git "reset" --hard` is allowed: the scrub deletes `"reset"`. The base allowed it too.

## Second opinion (Codex)

Did not run; see Not covered.

## Refuted (`not_reproduced`)

- AC2 needs a stash-specific deny case: refuted. `check.mjs` ac2 has an empty block list, and the Claude guard has no stash rule.
- The scrub and rules are a hand-synced duplicate of the Claude guard (smell): refuted. The spec mandates it and the parity test pins it.
- Block cases can pass when the wrong rule fires: refuted. Removing each rule turns at least one block case red.
- Gate K on the test header (`tests/pi-git-guardrails.Tests.ps1:2-7`) and its property list (`:9-19`): refuted. This repo's documented test-header pattern allows both (see `tests/block-destructive-vcs.Tests.ps1`).

## Not covered

- **Second opinion.** The `codex` MCP server failed to connect (`CONNECTION_CLOSED`). It was retried twice, and `mcp__codex__codex` was never available. Per the instruction to use that server read-only, I did not switch to the `codex` CLI. No Codex findings were raised or validated.
- **Lenses skipped:**
  - Architecture: no new module, cross-module import, public API or dependency change.
  - Pipelines: no CI/CD definition or release script. The `setup.*` edits are string-only.
- **Findings store.** Not written: the run instructions allow editing only this report. Every confirmed, refuted and unverified finding is recorded in this file instead.
- **PSScriptAnalyzer.** It ran per file on the two changed PowerShell files with `./PSScriptAnalyzerSettings.psd1`, not `-Recurse` over the tree.
- **Unverified findings:** none.

### Seats and models

| Seat | Model |
|---|---|
| Bugs, Security and Spec lenses | `opus` |
| Standards, Scope, Tests, Performance, Docs and Comments lenses | `sonnet` |
| Validator batch 1 (multi-part HIGH bypass claims) | `opus` |
| Validator batches 2–7 | `sonnet` |
| Four tie-break validators (`+refspec`, `bash -c`, escaped `\'`, backslash-newline) | `opus` |

The tie-breaks moved `+refspec` and `bash -c` to pre-existing, not blocking. They kept B2 and B3 blocking.

## Verdict

**Not ready: 19 blocking findings** (B1–B3, S1, T1–T7, K1–K8). The release-relevant one is B1: one regex alternative plus a test case. B2 and B3 need either a small scrub fix or the user's explicit acceptance as a documented trade-off against parity.
