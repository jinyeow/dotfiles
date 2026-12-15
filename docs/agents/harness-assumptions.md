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
| Opus orchestrator (unattended) | A Sonnet session running the review loop shortens `code-review` | Runs 4 to 7: every Sonnet session that ran the review bundled lenses or skipped validation. Run 8 on Opus ran it in full. The lens hook now enforces the bundling part. Ablation A: a Sonnet session kept every lens and the validation pass, but rated the gate K comment a nit twice, ran Security on Sonnet once, and missed the non-seeded bypasses the Opus runs found | $2.19 to $4.86, the largest single role | A cheaper model keeps every blocking rating and model seat the Opus runs keep. Ablation A says not yet |
| Lens hook (PreToolUse on Agent) | Orchestrators bundle lenses into shared subagents | Runs 7, 10 and 11 bundled. Run 12: 37 Agent calls, none denied | None measurable | A model runs one subagent per lens with the hook in log-only mode, across the ablation's runs |
| One subagent per lens | A lens sharing a context with others finds less | Run 12 cost about $3 more than run 11 for the split. Run 11, with bundled later cycles, stored 15 blocking findings; run 12 stored 5. No run shows a bug that only a split lens caught. Ablation C: bundled two per subagent lost no seed, at $5.39 and $3.09 against the baseline's $5.05 and $7.31 | About $0.24 per lens per cycle | A second fixture repeats ablation C's result; then bundle, and retire the lens hook with it |
| Bugs and Security lenses | The core bypass and logic bugs need a dedicated lens | 5 fixed blocking findings across runs 9 to 12, 3 of them raised by both. Run 11 rejected its 5 Security findings as spec non-goals or follow-ups that the Claude guard shares | Part of the lens cost | Never on a guard or parser change; review per model |
| Tests lens | Builders leave test gaps | 3 fixed blocking findings (runs 8, 10, 11) | Part of the lens cost | Two model releases with no confirmed blocking Tests finding |
| Comments lens (gate K) | Builders write narrating comments | 9 fixed blocking findings (runs 10, 11), all comment edits | Part of the lens cost | A check enforces gate K, or two releases with no confirmed finding |
| Scope lens | Builders widen scope | 1 fixed blocking finding (run 8). Phase 4: builder 7 out-of-scope lines against the pipeline's 379 | Part of the lens cost | Two releases with no confirmed blocking Scope finding |
| Standards, Spec, Docs and Architecture lenses | Each covers what the others miss | No blocking finding raised by one of them alone in the stored runs. Spec shared one with Docs (run 12). Ablation B: without Standards, Docs and Architecture no seed was lost; Spec still reported the wrong doc path | About $0.24 each per cycle | A second fixture repeats ablation B's result, with a seed only Standards should catch |
| Validation pass | Lens findings carry false positives and wrong ratings | Of 79 stored findings, 5 refuted and 19 partly confirmed. Stores keep validated findings only, so the raw refutation rate is unknown. Ablation D: without it no seed was lost, at about $3 a run against $5 to $7. All 20 of D's unvalidated blocking findings were true. With five planted false claims, validation refuted all five in both runs; without it, both runs blocked on all five | $1.45 to $2.25 | Lenses and the orchestrator drop contradicted claims from the verdict on their own |
| Same builder fixes findings | A fresh fixer loses context and widens scope | Phase 4: 21 of 21 criteria and $21.98, against 20 of 21 and $36.22 for fresh fixers | Saves | A fresh fixer matches it on scope and cost |
| Fix blocking findings only | Fixing every finding causes regressions | Phase 0b: fixing every finding caused two of three losses | Saves | A full-fix arm loses nothing on the Phase 0b issues |
| Recheck only changed fixes | Rechecking everything costs much and still misses reverts | Run 12's third cycle missed a reverted fix. Run 13 reran 5 checks. The store write it needs has not run live (run 14 had no blocking finding) | Small | Not a candidate until it has run live once |
| Scenario runner at every tier | A scenario frozen before the build catches what the builder's own checks miss | The `evals/verify-tiers` fixtures: with no agent, the runner catches all 3 seeded failures. The first live runs are the comparison's new arm | None: no model | Not a candidate: it costs no model run |
| Acceptance verifier (T1 and T2) | A row can pass for the wrong reason, and a scenario can miss a defect | Phase 5 fixtures: the per-criterion verifiers it replaces caught 10 of 10. Its planted-defect check has not run live | Pending the first comparison of the new arm | Its planted defects never survive and it flags no row across a model release's runs |
| T2 human evidence review | A human catches what the evidence shows wrong | Run 10: the owner said merge and a bypass outside the criteria got through. An evidence table shows only what the criteria name | Owner time, 5 to 15 minutes | A human gate: changed only by the owner |
| Advisor (Fable 5.2, at most two calls) | A stuck builder needs a stronger model | Never called in runs 1 to 14; no Fable turn in any transcript | None so far | Unused across the next model release's eval runs |
| Sonnet builder escalation to Opus | A struggling Sonnet builder recovers on Opus | Never triggered: T2 runs use an Opus builder, and no T0 run stopped at the verify or cap rail | None so far | Unused across the next release's T0 runs |
| Deadline rail and 70% note | Runs loop or stall | No run reached 70% of its budget; the longest took about 36 of 240 minutes. Rails that did stop runs: review (run 6) and setup failures (runs 1 to 3) | None | Not a candidate: a backstop costs nothing until it fires |
| Verification run gate (a real run per criterion) | Tests alone let defects escape: they call the code in-process, run in a sandbox the shipped artifact never sees, or check less than the pass condition | jinyeow/hearth#32: every criterion named a `dotnet test --filter` call, the lint and the factory's verification step at the time passed them, and nobody ran the shipped binary until the user asked. The before-and-after comparison measures it: `evals/factory-baseline/compare.sh`, its report and the decision rule fixed before the runs | The report's extra USD per escaped defect avoided; pending the first comparison | The comparison's verdict is `not worth it`, and a rerun on the next model release agrees |
| Codex second opinion | A different model family catches what Claude lenses miss | Phase 8: Codex caught the seeded bug as blocking. Ablation E: Codex found 4 of 5 seeds, all also found by the Claude lenses; its one finding of its own, AI trailers against `ai-agents/AGENTS.md`, no Claude lens reported | About one Codex review | Its own findings stay ones a Claude lens or a check could catch |

## Ablation results (2026-12-05)

Two review-only runs per arm on run 14's branch with five seeded bugs, for $53.37
([`../../evals/afk/results/2026-12-05-ablation/grade.md`](../../evals/afk/results/2026-12-05-ablation/grade.md)).
Every run found the guard bypass, the wrong doc path and the scope edit, and blocked the bypass and
the scope edit. No arm lost a seed that the baseline found.

- A Sonnet session cost least ($1.85 and $4.20) and was less strict: it rated the gate K comment
  a nit twice and once ran every seat on Sonnet. The Opus orchestrator stays.
- Bundled lenses, fewer lenses and no validation each lost nothing on this fixture. Graded by hand,
  every blocking finding from the runs without validation was true. But given five planted false
  claims, runs without validation blocked on all five, and runs with it refuted all five, so the
  validation pass stays. With two runs
  on one fixture, none of them is deleted yet; each row names the check that would settle it.
- `code-review` runs most lenses on Sonnet at T2, where the roles table says Opus. Either the
  skill gains the tier rule or the table changes.

Rows outside the review (same-builder fixes, fix-blocking-only, recheck, acceptance verifier, advisor,
escalation, rails) need full runs or have not fired yet; they wait for the next model release.
