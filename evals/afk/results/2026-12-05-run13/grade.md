# Run 13 grade: issue #177 at T2, with the recheck rule

Same spec and setup as run 12 (`evals/afk/specs/177/spec-t2-parity.md`, the parity test in the
base commit a456614, the orchestrator and its lens hook in `~/.claude/`). The change: the skills
now rerun an earlier-fixed finding's check only when the previous cycle's fix commits changed
its code or its `fix_test`. Branch `feat/177-pi-git-guard-parity` at 12056d6.

## Outcome

Ready after three review cycles in about 36 minutes, $13.40 reported.

| Role | Cost (computed) |
|---|---|
| Orchestrator, Opus | $4.78 |
| Builder, Opus | $4.12 |
| Lenses: 8, 7 and 5 per cycle | $4.22 |
| Validators | $2.25 |
| Verifiers | $0.66 |

The computed total is $16.03 against $13.40 reported. The lens hook ran on all 33 Agent calls and
denied none; every lens ran in its own subagent.

## Checked afterwards

- AC1, AC2, AC3 and AC6 give `wrong=0`; AC4 gives no output. AC7: the parity test gives 20
  passed, 0 failed, and the branch changes no file under `claude/` and not the parity test.
- AC5: the four suites give 153 passed, 0 failed (parity 20, `setup-sh` 41, `setup` 26, Pi 66).
- Health floor: PSScriptAnalyzer reports the same 5 findings in untouched `psmux/plugins/` files
  as on base; shellcheck and `git diff --check` are clean.
- Probes: the escaped `\r` case and both cross-kind quote cases are blocked. Quoted messages and
  `git stash push` are allowed. As in run 12, the two escaped-double-quote commands are allowed,
  as the base Claude guard allows them.

## Review

- Cycle 1 sent 18 blocking findings. The builder fixed 14: A1 by also denying what the Claude
  guard's two-pass scrub denies, four test gaps (C1 to C4) and nine gate K comments. It rejected
  B1 to B4 as spec decisions: `bash -c` and `eval` payloads, a redirect before the flag,
  `clean -Xdf` and `push -4f`, and `push +ref` and `--mirror`. The base Pi guard blocked these by
  over-matching, and the base Claude guard allows all of them. `STATUS.md` hands them to the owner.
- Cycle 2 reviewed only the fix commits and found one gate K comment, fixed in 12056d6.
- Cycle 3 reviewed 12056d6 with five lenses and found nothing.

## The recheck rule

- Cycle 2 reran the checks of the five test fixes from cycle 1 (A1, C1 to C4) and recorded them
  in `verified_absent`. It did not list the nine comment fixes, though cycle 1's commits changed
  their code; its Comments lens reviewed those commits and raised only X2.
- 12056d6 deleted one comment line above `QUOTED`, inside A1's scope. Cycle 3 did not recheck A1
  by name, but its verifier ran the Pi test file, which holds A1's two fix tests, and it passed.
- The builder reported a `fix_test` for each test fix. The orchestrator wrote the findings store
  once, after cycle 1's review, and never again: every finding there is still `confirmed` with
  `fix_test` null. The fixed and verified fingerprints are only in the ledger. The rule's trigger
  was judged from the orchestrator's context, not from the store.

## Caveats

- All 10 branch commits carry a `Co-Authored-By` trailer. The sandbox has none of the owner's
  AI-reference guards, so this is the cloud environment's commit attribution, as in run 12.

## Verdict

Merge, as a draft for the owner's review. Every criterion passes and the health floor holds. The
bypasses the review raised follow from the spec's parity decision; issue #319 covers the
`bash -c` and escape cases. On current main the Claude guard still allows `push -4f`,
`push --mirror` and `push 2>&1 --force`, which #319 does not list.
