---
name: refine-until-ready
description: Review a change and fix what blocks it, in small in-scope fixes, until nothing blocking is left. Each cycle runs code-review, then fix-findings, then verification as deep as the spec's risk tier asks, and stops when the change is ready or a rail trips (cap, scope, size budget, reappearance, oscillation, no progress, verify, review). Use when the user wants a change reviewed and fixed, repeatedly, until nothing blocking is left.
---

# Refine Until Ready

Review a change and fix what blocks it, in small in-scope fixes, until nothing blocking is left.

This skill is a thin orchestrator. [`code-review`](../code-review/SKILL.md) emits findings,
[`fix-findings`](../fix-findings/SKILL.md) fixes them, and this skill decides whether to go
again. It owns the loop, the ready gate and the rails. It does not review or fix anything
itself. The store, the ledger and the rail definitions are in
[`../_shared/findings-schema.md`](../_shared/findings-schema.md).

## Quick start

```
/refine-until-ready [ref-or-range | --pr <n>] [--cap 5]
```

The scope argument goes to `code-review` step 1. `--cap` sets the cycle limit (default 5). The
blocking rule is the one in [`../_shared/review-rubric.md`](../_shared/review-rubric.md): HIGH and
MED findings block, a LOW finding blocks only when it meets a blocking criterion, and other
findings are only reported.

## Cycle

```
code-review → fix-findings → verify by tier → evaluate → repeat | stop
```

1. Review. Call the Skill tool with `code-review`; a reviewer you brief yourself does not count. Cycle 1 reviews the full diff against the frozen base and fixes
   `base_sha` and `review_session_id`. Each later cycle reviews only the delta since the previous
   cycle's head. For each fingerprint fixed in an earlier cycle, it runs that finding's
   `fix_verification` again on the new head only when the previous cycle's fix commits changed the
   finding's `file` and `scope`, or its `fix_test`. A pass goes in `verified_absent`, a failure reopens the finding.
   A fixed finding whose code and `fix_test` those commits did not change keeps its status without
   a check.
   A finding outside that delta goes to the final report and does not enter the loop. Record the
   range in the ledger's `reviewed_range`.
   The review runs in fresh subagent contexts. When this session cannot start subagents (no
   Agent tool, or the runtime refuses the spawn), stop at the `review` rail: a review written in
   the builder's own context is no review.
2. Fix. Run `fix-findings` on the open blocking findings. It returns `suite_green`,
   `lint_clean`, the fixed and rejected fingerprints, and any scope breach. When the builder runs
   this loop (from `implement`), the builder fixes the findings itself, as `fix-findings` "Who
   fixes" says; fresh fixers are the fallback. When an orchestrator runs this loop for a builder
   subagent, it sends the findings to that builder and takes its reply as `fix-findings`' return.
   It then writes that reply to the store as `fix-findings` would: each fixed finding at
   `status: fixed` with its `fix_test`, and each rejected one at `status: rejected` with its
   `status_reason`. The next cycle's recheck reads `fix_test` from the store.
3. Prove. Run the Scenario runner on the new head (see
   [`../prove-it/SKILL.md`](../prove-it/SKILL.md) "Depth by risk tier"). Each FAIL row is a
   blocking finding (lens `spec`, origin `introduced`) for the next cycle, with the row and the
   scenario's transcript as its evidence. The spec's risk tier adds:
   - T0: nothing more.
   - T1 and T2: on cycle 1, start the acceptance verifier that `prove-it` "As the acceptance
     verifier" describes. Each failure it returns, a NOT MET verdict or a survivor included, is a
     blocking finding (lens `spec`, origin `introduced`). On later cycles, it checks the new rows
     and verdicts again.
   - A criterion marked `after merge` or `attended` gets no run in the loop.
   - No spec: when `prove-it` established a base-versus-branch case for this change, run that case
     again on the new head. A behaviour regression is a blocking finding (lens `bugs`, origin
     `introduced`).

   These findings go to the same fixer as the review's findings.
4. Evaluate the ready gate, then the rails. Go again or stop.

### Ready gate

Stop and report "Ready" when all of these hold:

- No confirmed, introduced, blocking finding is left unfixed. Rejected, parked and accepted
  (`wontfix`) findings do not count.
- `fix-findings` returned `suite_green: true` and `lint_clean: true` for this cycle.
- Every built criterion has a PASS Evidence row from the Scenario runner on the head, and its
  base row in the spec. Every `judged` criterion has a MET verdict. At T1 and T2 the acceptance
  verifier returned no failure and no survivor. A test result alone is no row. A criterion
  marked `after merge` or `attended` is exempt: the report lists it as pending. With no spec,
  the `prove-it` case, when there is one, shows no regression.

The loop uses the signals `fix-findings` returns. It does not run the tests or the linter again.

### Rails

When a rail trips, stop. Set each open blocking finding to `parked` with the rail as its
`status_reason`, then hand back to the user with the open findings and the reason.

| Rail | Trips when |
|---|---|
| cap | the cycle count reaches `--cap` (default 5) |
| scope | a fix touched a file outside its finding's `intended_files` |
| size budget | the cumulative lines changed by fixes (`fix_lines_added`) exceed 50% of the original diff's changed lines |
| reappearance | a fingerprint that an earlier cycle fixed comes back |
| oscillation | the open set returns to a state seen in an earlier cycle, for example A fixed, then B, then A again |
| no progress | a cycle fixes nothing and rejects nothing |
| verify | an acceptance criterion still fails its scenario or check after 2 cycles that tried to fix it |
| review | this session cannot start the review's subagents |

All rails work on fingerprints, never on line numbers (findings-schema.md).

## Final report

End with the outcome (Ready, or the rail that stopped the loop), the cycles run, the findings
fixed, rejected and parked with their reasons, the findings outside the reviewed deltas, the
pre-existing and non-blocking findings, the `after merge` and `attended` criteria still pending,
and what was not covered.

## Notes

- Reviewer and fixer models: [`../_shared/reviewer-models.md`](../_shared/reviewer-models.md),
  including its Fixer pin section.
- Frozen base. Capture `base_sha` once on cycle 1. Every later cycle computes origin against it,
  so origin and the rails stay stable as fixes shift lines.
- User interrupt. Any message during the loop stops it at the next safe point: finish the
  in-flight worker batch, let the orchestrator write the store and commit any fix-unit already
  verified green, then stop before the next review, fix or commit step. The worktree and the
  store stay consistent.
- The working store is `findings-store/` in the runtime's own config home (`~/.claude/`,
  `~/.codex/` or `~/.pi/`), outside the repo, and is never committed.
