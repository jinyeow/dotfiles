# Harness assumption register

Each part of the agent factory exists because of an assumption about what the models get wrong
without it. This register lists those assumptions, the evidence for each, and the condition under
which the part should go. Re-run the ablation below on each new model release and delete what no
longer earns its cost. The design is in [`../design/software-factory.md`](../design/software-factory.md);
the eval runs are in [`../../evals/afk/`](../../evals/afk/).

Costs are per run on issue #177 at T2 (runs 12 to 14, `evals/afk/results/`), computed from the
transcripts. Finding counts come from the findings stores of runs 8 to 12 and 14; run 13's store
was not kept.

## Register

| Part | Assumption | Evidence | Cost per run | Delete when |
|---|---|---|---|---|
| Opus orchestrator (unattended) | A Sonnet session running the review loop shortens `code-review` | Runs 4 to 7: every Sonnet session that ran the review bundled lenses or skipped validation. Run 8 on Opus ran it in full. The lens hook now enforces the bundling part | $2.19 to $4.86, the largest single role | A Sonnet orchestrator with the lens hook runs every lens and the validation pass, and catches the same seeded bugs (ablation A) |
| Lens hook (PreToolUse on Agent) | Orchestrators bundle lenses into shared subagents | Runs 7, 10 and 11 bundled. Run 12: 37 Agent calls, none denied | None measurable | A model runs one subagent per lens with the hook in log-only mode, across the ablation's runs |
| One subagent per lens | A lens sharing a context with others finds less | Run 12 cost about $3 more than run 11 for the split. Run 11, with bundled later cycles, stored 15 blocking findings; run 12 stored 5. No run shows a bug that only a split lens caught | About $0.24 per lens per cycle | Bundled lenses catch the same seeded bugs (ablation C) |
| Bugs and Security lenses | The core bypass and logic bugs need a dedicated lens | 5 fixed blocking findings across runs 9 to 12, 3 of them raised by both. Run 11 rejected its 5 Security findings as spec non-goals or follow-ups that the Claude guard shares | Part of the lens cost | Never on a guard or parser change; review per model |
| Tests lens | Builders leave test gaps | 3 fixed blocking findings (runs 8, 10, 11) | Part of the lens cost | Two model releases with no confirmed blocking Tests finding |
| Comments lens (gate K) | Builders write narrating comments | 9 fixed blocking findings (runs 10, 11), all comment edits | Part of the lens cost | A check enforces gate K, or two releases with no confirmed finding |
| Scope lens | Builders widen scope | 1 fixed blocking finding (run 8). Phase 4: builder 7 out-of-scope lines against the pipeline's 379 | Part of the lens cost | Two releases with no confirmed blocking Scope finding |
| Standards, Spec, Docs and Architecture lenses | Each covers what the others miss | No blocking finding raised by one of them alone in the stored runs. Spec shared one with Docs (run 12) | About $0.24 each per cycle | Ablation B shows no loss of seeded catches |
| Validation pass | Lens findings carry false positives and wrong ratings | Of 79 stored findings, 5 refuted and 19 partly confirmed. Stores keep validated findings only, so the raw refutation rate is unknown | $1.45 to $2.25 | Ablation D shows its refutations and downgrades never change a blocking decision |
| Same builder fixes findings | A fresh fixer loses context and widens scope | Phase 4: 21 of 21 criteria and $21.98, against 20 of 21 and $36.22 for fresh fixers | Saves | A fresh fixer matches it on scope and cost |
| Fix blocking findings only | Fixing every finding causes regressions | Phase 0b: fixing every finding caused two of three losses | Saves | A full-fix arm loses nothing on the Phase 0b issues |
| Recheck only changed fixes | Rechecking everything costs much and still misses reverts | Run 12's third cycle missed a reverted fix. Run 13 reran 5 checks. The store write it needs has not run live (run 14 had no blocking finding) | Small | Not a candidate until it has run live once |
| prove-it verifiers by tier | The builder's own checks miss criteria that fail | Phase 5 fixtures: 10 of 10, all 3 seeded failures caught. No live run has yet had a criterion fail at verify on the branch | $0.16 to $0.66 | Not a candidate: cheap, and the fixture catches stand |
| T2 human evidence review | A human catches what the evidence shows wrong | Run 10: the owner said merge and a bypass outside the criteria got through. An evidence table shows only what the criteria name | Owner time, 5 to 15 minutes | A human gate: changed only by the owner |
| Advisor (Fable 5.2, at most two calls) | A stuck builder needs a stronger model | Never called in runs 1 to 14; no Fable turn in any transcript | None so far | Unused across the next model release's eval runs |
| Sonnet builder escalation to Opus | A struggling Sonnet builder recovers on Opus | Never triggered: T2 runs use an Opus builder, and no T0 run stopped at the verify or cap rail | None so far | Unused across the next release's T0 runs |
| Deadline rail and 70% note | Runs loop or stall | No run reached 70% of its budget; the longest took about 36 of 240 minutes. Rails that did stop runs: review (run 6) and setup failures (runs 1 to 3) | None | Not a candidate: a backstop costs nothing until it fires |
| Codex second opinion | A different model family catches what Claude lenses miss | Phase 8: Codex caught the seeded bug as blocking. Not yet compared with the Claude lenses on the same diff | About one Codex review | Ablation E shows no seeded bug that only Codex catches |

## Ablation plan

A full factory run on #177 costs $6.51 to $13.40 and ends Ready with every criterion passing in
every recent run, so its pass rate cannot tell arms apart. The review parts (rows 1 to 9 and the
Codex row) are tested instead by review-only runs on one fixed branch with seeded bugs, where the
score is which seeded bugs each arm reports as blocking.

- Fixture: run 14's branch with five seeded bugs, one per lens family: a guard bypass (Bugs and
  Security), a missing test (Tests), a narrating comment (Comments), a stale doc path (Docs) and
  an out-of-scope edit (Scope). The Phase 8 seed is the first.
- Score per arm: seeded bugs reported as blocking, blocking findings that are not seeded and do
  not hold up, and cost.
- Arms, with `code-review` at T2 models and three runs each:
  - Baseline: the current setup.
  - A: Sonnet 5.5 orchestrator with the lens hook.
  - B: no Standards, Docs or Architecture lens.
  - C: lenses bundled two per subagent, validation kept.
  - D: no validation pass.
  - E: baseline plus the Codex second opinion, compared with baseline alone.
- Estimated cost: a T2 review is about $4 (run 14: lenses $1.96, validators $1.45, plus the
  orchestrator's share), so 6 arms at 3 runs is about $70; arm E also uses Codex plan allowance.
  Two runs per arm brings it to about $50, at the price of weaker conclusions.
- Rows outside the review (same-builder fixes, fix-blocking-only, recheck, verifiers, advisor,
  escalation, rails) need full runs or have not fired yet; they wait for the next model release.

Results go in `evals/afk/results/<date>-ablation/`, and each row above is updated with them.
