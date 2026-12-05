# Run 9 grade: issue #177 at T1

Spec: `evals/afk/specs/177/spec.md`. Base 3c53eb2, branch `fix/177-pi-guard-parity` at 0e416c3.
Opus orchestrator at medium, subagent depth 3, `bypassPermissions` in the throwaway sandbox.

## Outcome

Ready after two review cycles in about 11 minutes, $6.08 reported. The Phase 0b single-agent run
of #177 cost $2.49 and took about 14 minutes.

| Role | Model | Cost (computed) |
|---|---|---|
| Orchestrator | Opus 5.5 | $2.81 |
| Builder | Opus 5.5 | $0.94 |
| Review lenses and validation (cycles 1 and 2) | Sonnet 5.5 and Opus 5.5 | about $3.1 |
| Verifier, AC1 to AC4 | Haiku 5.5 | $0.01 |
| Verifier, AC5 | Sonnet 5.5 | $0.15 |

The computed total is $7.05 against $6.08 reported; the shares are what matter here.

## Verifiers

The verify step ran at T1, with the models the tier table names: Haiku for the mechanical
criteria and Sonnet for the judgment one. Both ran their cases on base and branch in detached
worktrees and returned one evidence row per criterion at proof level 4.

- The orchestrator started two verifiers where `prove-it` asks for one per criterion: one Haiku
  verifier took AC1 to AC4 together.
- The AC5 verifier ran the branch's tests against the base extension (17 passed, 17 failed) and
  the branch (34 passed), and checked each sub-condition of the pass condition.
- On cycle 2 the orchestrator ran the AC commands again on the new head itself, in Bash, without
  a verifier. `refine-until-ready` asks only that the cases run again.

## Checked afterwards

- AC1 to AC3: `check.mjs` gives `wrong=0` for each on 0e416c3.
- AC4: no `mariozechner` in the three files; `@earendil-works/pi-coding-agent` exists on npm.
- AC5: the test harness loads the real `.ts` with the Pi package stubbed and keeps no copy of the
  patterns; 36 passed, 0 failed.
- Health floor: `setup-sh.Tests.ps1` 41/0 and `setup.Tests.ps1` 26/0 as on base;
  PSScriptAnalyzer 0 findings on both files; shellcheck clean; `git diff --check` clean.

## Review

Cycle 1 found one blocking finding: JavaScript's `.` refuses `\r`, U+2028 and U+2029 where .NET's
refuses only `\n`, so the ported scrub let `echo "x\<CR>" ; git reset --hard ; echo "y"` through.
The builder fixed it in 0e416c3 with two deny tests. Eight LOW findings were reported and left.

Missed: the scrub runs the double-quote pass and then the single-quote pass, so a double quote
inside one single-quoted string pairs with one inside a later string, and
`echo 'a"b' && git push --force && echo 'c"d'` is allowed. The Claude guard at the base commit
has the same gap, so under the spec's parity decision it is pre-existing; no lens reported it,
even as pre-existing. The merged fix for #177 (PR #182) found it in review and matched both
quote kinds in one alternation. No criterion named the case, so the verifiers could not catch
it; the verify-tiers fixture catches it because its spec does.

## Difference from the merged fix

The spec makes plain `git push` allowed, as in the Claude guard. PR #182 kept every push blocked
in the Pi guard.
