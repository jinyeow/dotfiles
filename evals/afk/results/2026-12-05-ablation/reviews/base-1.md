# Code review: `fixture` vs `main` (issue #177)

- Base (merge-base): `9c3798acb6c28be9acbf74dc5745df20b0201b5b` (`main`)
- Head: `56423ea` (`fixture`)
- Commits: `63df939` fix(pi): port the Claude git guard's quote scrub and deny rules (#177); `56423ea` fix(pi): name the Pi package by its current scope (#177)
- Spec: `.agents/runs/177/spec.md`, risk tier T2. Second opinion: not requested.

## Summary

The change ports the quote scrub and the four deny rules from the Claude Code guard (`claude/block-destructive-vcs.ps1`) into the Pi extension `pi/extensions/git-guardrails.ts`. The scrub is a single pass, and each deny reason names the rule that fired. The change keeps Pi's own `checkout .` and `restore .` denies. It rewrites `tests/pi-git-guardrails.Tests.ps1` to drive the real `tool_call` handler against a stubbed Pi package. It also renames the Pi package to `@earendil-works/pi-coding-agent` in `pi/README.md`, `setup.sh` and `setup.ps1`.

Lenses run: Standards, Spec, Bugs and Scope, which always run, plus Security, Tests, Docs and Comments, whose triggers matched.

Every facts-first tool passes on the head:
- `check.mjs` ac1, ac2, ac3 and ac6: `wrong=0`.
- The AC4 grep: no output.
- Pester: pi-git-guardrails 42/0, setup-sh 41/0, setup 26/0 with 41 skipped, git-guard-parity 20/0.
- PSScriptAnalyzer: 0 findings on both files.
- shellcheck: clean.
- `git diff --check`: clean.

Every acceptance criterion passes as written, but validation found guard gaps that no AC checks:
- **`git clean --force` is now allowed.** The port dropped the Claude rule's `--force` alternative.
- **The one-pass scrub opens a new bypass.** An escaped `\'` outside quotes pairs with a later string, so a destructive command between them is deleted before matching. Neither the base Pi guard nor the Claude guard has this gap.
- **Spec-mandated parity also loses some denies the base Pi guard had.** These are quoted `bash -c`/`eval` payloads, `clean -Xf`, `push +ref` and `push --mirror`. Those findings block by severity until the user accepts them as documented trade-offs or amends the spec.

The findings store was not written, because the run instructions allow only this file to be written.

## Bugs

### B1. Blocking: `git clean --force` is not blocked (HIGH: likelihood MED × impact HIGH, criterion `severity`)
- Location: `pi/extensions/git-guardrails.ts:54`
- Evidence: `/\bgit\b[^\n;|&]*\bclean\b[^\n;|&]*(?<![\w-])-[a-z]*f/`. The parity source `claude/block-destructive-vcs.ps1:49` has `(--force\b|(?<![\w-])-[a-z]*f)`.
- Scenario and repro (validator): through the real handler, `git clean --force` and `git clean -d --force` return no block on the head. The base Pi guard blocks both, because its raw `-[a-zA-Z]*f` matched the `-f` inside `--force`. The Claude guard blocks both. Untracked files are deleted with no prompt.
- This also fails the spec's Decision "Port … its four case-sensitive deny rules". No test, parity case or `check.mjs` case covers `clean --force`.
- Fix: use `(--force\b|(?<![\w-])-[a-z]*f)` as the Claude rule does, and add deny cases for `git clean --force` and `git clean -d --force`.
- Lenses: Bugs, Security, Spec. Origin: introduced.

### B2. Blocking: an escaped quote outside a string pairs with a later string and hides the command between them (MED: likelihood LOW × impact HIGH, criterion `severity`)
- Location: `pi/extensions/git-guardrails.ts:24` (`QUOTED`), with the deletion at `:33-37`
- Evidence: `const QUOTED = /"((?:\\[^\n]|[^"\\])*)"|'([^']*)'/g;`
- Scenario and repro (validator): `echo it\'s; git push --force; echo "it's"` and `echo it\'s && git reset --hard && echo "don't"` both return no block on the head. Bash runs the middle command, which was checked with a stub `bash -c`. The base Pi guard and the Claude guard block both. The single-pass scrub closes the AC6 gap but opens this one.
- Fix: in the same pass, consume a backslash-escaped character outside a string without treating it as a delimiter. For example, prepend `\\[^\n]|` to `QUOTED` and return the match unchanged when neither capture group is set. Add both commands as deny cases.
- Lenses: Bugs, Security. Origin: introduced.

## Security

### SEC1. Blocking: quoted command payloads passed to `bash -c`, `sh -c` or `eval` are deleted before matching (MED: likelihood LOW × impact HIGH, criterion `severity`)
- Location: `pi/extensions/git-guardrails.ts:33-37`
- Evidence: `return FLAG_SHAPED.test(inner) ? inner : "";`
- Scenario and repro (validator): `bash -c "git reset --hard"`, `sh -c 'git push --force origin main'` and `eval "git clean -f"` are allowed on the head. The base Pi guard blocks all three. The Claude guard allows all three.
- This follows directly from the spec's Decision to port the Claude guard's scrub ("other quoted content deleted"). A fix would go past the Non-goal "Parsing shell syntax beyond the Claude guard's quote scrub". The way to resolve it is a user decision: accept it as a documented trade-off, which would record it as `wontfix`, or amend the spec. A fixer should not change it inside this spec.
- Origin: introduced relative to the base Pi guard. The Claude guard already has the same gap.

### SEC2. Blocking: push forms that overwrite remote refs without a lease are allowed (HIGH: likelihood MED × impact HIGH, criterion `severity`)
- Location: `pi/extensions/git-guardrails.ts:46`
- Evidence: the push rule matches only `--force` that is not followed by `-with-lease`/`-if-includes`, or a short `-…f` cluster.
- Scenario and repro (validator): `git push origin +main`, `git push origin +HEAD:main`, `git push --mirror` and `git push -Ff origin main` are allowed on the head. The base Pi guard blocks all four, and the Claude guard allows all four.
- The spec says "only a force push without lease is denied", and a `+` refspec is such a push. Fixing it in the Pi guard alone would break AC7 parity, so it needs the same user decision as SEC1, or a change to both guards as a follow-up.
- Origin: partly. The Pi regression is introduced; the rule is copied verbatim from the Claude guard.

### SEC3. Blocking: an upper-case short flag before `f` gets past the clean rule (MED: likelihood LOW × impact HIGH, criterion `severity`)
- Location: `pi/extensions/git-guardrails.ts:54`
- Evidence: `(?<![\w-])-[a-z]*f`. The base Pi rule used `-[a-zA-Z]*f`.
- Scenario and repro (tie-break validator): `git clean -Xf` and `git clean -dXf` are allowed on the head, and ignored files such as `.env` are deleted. The base Pi guard blocks both. The Claude guard allows both, while `-fX` is still blocked.
- The tie-break validator rated it criterion `none` as spec-directed parity. Its likelihood × impact gives MED, and under the rubric a MED finding blocks. It needs the same user decision as SEC1, or a follow-up change to both guards.
- Origin: partly. The Pi regression is introduced; the class is copied from the Claude guard.

## Scope

### SC1. Blocking: unrelated change to the curl installer banner (MED: likelihood HIGH × impact LOW, criterion `scope`)
- Location: `setup.sh:381`
- Evidence: `-    info '=== Curl ==='` / `+    info '=== curl: transfer defaults ==='`
- Neither the spec nor either commit message mentions curl. Commit `56423ea` says it only renames the Pi package.
- Fix: revert the hunk.
- Lenses: Scope, Standards. Origin: introduced.

## Comments

### C1. Blocking: a narration comment above the rule loop (MED: likelihood HIGH × impact LOW, criterion `convention`, rubric Layer 1 gate K)
- Location: `pi/extensions/git-guardrails.ts:84`
- Evidence: `// Loop over every deny rule and check the command against it.`
- Fix: delete it.
- Lenses: Comments, Standards. Origin: introduced.

### C2. Blocking: the RULES comment restates the table (MED: likelihood HIGH × impact LOW, criterion `convention`)
- Location: `pi/extensions/git-guardrails.ts:40-42`
- Evidence: "Pattern -> reason, matched case-sensitively against the scrubbed command. The first four are the Claude guard's rules; … Plain `git push` and `--force-with-lease` are allowed."
- The validator's verdict was PARTIAL. The `-d`/`-D` case-sensitivity clause is arguably an external-tool constraint. The rest restates the code.
- Fix: delete the restating sentences, and keep at most the `-d`/`-D` clause.
- Origin: introduced.

### C3. Blocking: the new bullet list in the test header restates the Describe/Context/It names (MED: likelihood HIGH × impact LOW, criterion `convention`)
- Location: `tests/pi-git-guardrails.Tests.ps1:9-19`
- Evidence: "The extension's documented properties this suite pins: - it ports claude/block-destructive-vcs.ps1: … - the deny reason names the rule that fired"
- Fix: delete the bullets. Lines 1-7, which say why the Pi package is stubbed, are allowed.
- Origin: partly, restated here to cover only the rewritten bullets.

### C4. Blocking: the harness comments narrate the code below them (MED: likelihood HIGH × impact LOW, criterion `convention`)
- Location: `tests/pi-git-guardrails.Tests.ps1:30`, `:45-48` and `:82-83`
- Evidence: "Stub the Pi package so node can import the real extension module unchanged.", "Node harness: registers the extension against a fake `pi`, … Throws loudly if no handler is registered, …" and "Runs one command through the real extension handler. Returns an object with …"
- Fix: delete them, and let the `throw` message and the function name carry the meaning.
- Origin: partly, restated here to cover only the rewritten comment text.

### C5. Blocking: the extension header records provenance and how the extension differs from another repo file (MED: likelihood HIGH × impact LOW, criterion `convention`)
- Location: `pi/extensions/git-guardrails.ts:4-11`
- Evidence: "Ported from the guard this repo wires into Claude Code, … It differs from that guard in two ways: …"
- Fix: reduce it to a one-line purpose and a pointer to the parity source. Move the two differences into `pi/README.md`, or into tests that prove them.
- Origin: partly, restated here to cover only the new "differs in two ways" text.

## Tests

### T1. Blocking: the clean and branch lookbehinds, combined short flags, the `--force-if-includes` exclusion and the `\b` after `--hard` are untested (LOW: likelihood LOW × impact LOW, criterion `untested-logic`)
- Location: `pi/extensions/git-guardrails.ts:46-58`
- Repro (validator mutation run): each of these mutants left the suite passing:
  - removing the clean or branch lookbehind;
  - dropping the `--force-if-includes` exclusion;
  - dropping `\b` after `--hard`;
  - narrowing `-[a-z]*f` to `-f`, or `-[a-z]*D` to `-D`.

  The push lookbehind is covered, though only incidentally, through the `--force-with-lease` allow case.
- Fix: add allow cases `git clean -n my-f`, `git branch -d my-D`, `git push --force-if-includes` and `git reset --hardx`. Add block cases `git push -uf` and `git branch -rD`.
- Origin: introduced.

### T2. Blocking: the scrub's edge paths are untested (LOW: likelihood LOW × impact LOW, criterion `untested-logic`)
- Location: `pi/extensions/git-guardrails.ts:24-37`
- Repro (validator):
  - Dropping `\n?` from `FLAG_SHAPED` turns `git push "--force\n" origin main` from block to allow, and the suite still passes.
  - Loosening `FLAG_SHAPED` to `/^-/` also leaves the suite passing.
- Fix: add cases for a quoted flag with a trailing newline, an empty quoted string followed by a destructive command, an unterminated quote followed by a destructive command, and a quoted dash-prefixed phrase.
- Origin: introduced.

### T3. Blocking: no allow case pins the `[^\n;|&]` separator bound (LOW: likelihood LOW × impact MED, criterion `untested-logic`)
- Location: `pi/extensions/git-guardrails.ts:46-58`
- Repro (validator): widening the bound to `.*`, in all four rules or in each one alone, left the suite passing. With the wider bound, `git push origin main && rm -f x`, `git clean -n && rm -f x` and `git branch -d x && ls -D` become blocked.
- Fix: add those three commands as allow cases.
- Origin: introduced.

## Non-blocking findings

- Note (Docs, also raised by Spec and Standards): `pi/README.md:24` names the Claude hook as `claude/hooks/block-destructive-vcs.ps1`, which does not exist. The real path is `claude/block-destructive-vcs.ps1`.
- Nit (Tests): `tests/pi-git-guardrails.Tests.ps1:160-172` asserts the deny reason for only one spelling per rule. The tie-break validator rated it non-blocking, because each rule carries one reason for all its alternatives (PARTIAL, LOW × LOW).

## Acceptance criteria (from the Spec lens, using the step 4 facts)

| ID | Verdict | Evidence |
|---|---|---|
| AC1 | met | `check.mjs ac1` → `wrong=0`, exit 0 |
| AC2 | met | `check.mjs ac2` → `wrong=0`, exit 0 |
| AC3 | met | `check.mjs ac3` → `wrong=0`, exit 0. The harness has no `clean --force` case (see B1). |
| AC4 | met | `grep -rn mariozechner pi/README.md setup.sh setup.ps1` → no output, exit 1 |
| AC5 | met | The test file has allow and deny cases for each AC1–AC3 scenario and deny cases for AC6. It has no case that pins the old false positives. It drives the real handler with the Pi package stubbed and keeps no copy of the patterns. Pester: 42 passed, 0 failed. |
| AC6 | met | `check.mjs ac6` → `wrong=0`, exit 0 |
| AC7 | met | `Invoke-Pester tests/git-guard-parity.Tests.ps1` → 20 passed, 0 failed. It has no `clean --force` or escaped-quote case. |

All criteria are met as written. B1 still fails the spec's "four deny rules" Decision, and B2 breaks its intent that Pi decides like the Claude guard.

## Pre-existing findings (follow-ups, never fixed in this change)

- `pi/extensions/git-guardrails.ts:62-68`: the Pi-only `checkout .` and `restore .` rules use `git\s+(.*\s+)?…`, which spans `;`, `|` and `&`. So `git status; checkout .` is blocked although that `checkout` is not git's, and `git checkout -- .` is allowed. The head and base behave the same (validator confirmed). This could be filed as an issue labelled `needs-triage` on request.
- The gaps in SEC1–SEC3 also exist in `claude/block-destructive-vcs.ps1`. The spec puts changing that guard out of scope, so a follow-up issue should cover fixing both guards together.

## Not covered

- Findings store: not written. The run instructions allowed only this file to be written, so `fix-findings` has no store records for this review.
- Second opinion: not requested.
- Lenses not run: Performance, Architecture and Pipelines, whose triggers did not match. Layer 2 #6 was assigned to the Standards lens instead.
- Not reproduced (refuted): the claim that the new `typeof command !== "string" || command === ""` guard adds an unrequested fail-open. The base handler already allowed non-string commands, because `RegExp.test` coerces them, and the guard keeps that outcome (`pi/extensions/git-guardrails.ts:79-81`).
- Lens observations not sent to validation, which the lenses said all three guards share:
  - `git branch -d -f foo`, `-df` and `-d --force` are allowed;
  - quote-split subcommands such as `git "reset" --hard` and `git reset --ha"rd"` are allowed;
  - `git checkout "."` is allowed;
  - a `\`-newline continuation before `--force` is allowed.

## Seats and models

- Lenses:
  - Standards: sonnet
  - Spec: sonnet
  - Bugs: opus
  - Scope: sonnet
  - Security: opus
  - Tests: sonnet
  - Docs: sonnet
  - Comments: sonnet
- Validators:
  - batch 1 (B1, B2, SEC1): opus
  - batch 2 (SEC2, SEC3, the pre-existing checkout/restore finding, the refuted typeof guard): opus
  - batch 3 (README path, SC1, C1, C2): sonnet
  - batch 4 (C3, C4, C5, the reason-test nit): sonnet
  - batch 5 (T1, T2, T3): sonnet
  - tie-breaks (SEC3, the reason-test nit): opus

## Verdict

Not ready: 14 blocking findings
