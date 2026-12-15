# Verification means a real run of the shipped artifact

## Status

Accepted (2026-12-08; amended 2026-12-10). Supersedes the "command or scenario" wording of
decision 1 in [`software-factory-principles-and-gates.md`](software-factory-principles-and-gates.md).

## Context

Decision 1 of the factory ADR asks for a verification surface per acceptance criterion: a
command or a scenario, with a pass condition. A test-runner call met that wording. On
jinyeow/hearth#32 each criterion named a `dotnet test --filter` call, the spec lint passed it, and
the verifiers ran those filters. Nobody ran the shipped `hearth` binary until the user asked.
Tests can call the code in-process, run in a sandbox the shipped artifact never sees, and check
less than the pass condition asks. The evidence also stayed in the session, so a reviewer of the
PR or the issue could not see what the tool printed.

The first version of this decision let the build design and run each Verification run after it
wrote the code. The comparison in `evals/factory-baseline/results/compare/2026-12-09/` showed the
gap. Nothing proved a run could work, or failed on the base, before the build, so two runs
stopped at a rail only at the end. At T0 the builder reported its own evidence. Agent verifiers
designed each case at T1, at $2 to $9 a run, and a fix could move what a run checked. The
amendment moves the scenarios to spec time and freezes them.

## Decision

1. Each acceptance criterion has a Verification run: the artifact as it ships, driven through its
   public surface, in a scenario. A CLI runs its published binary. A service or web app runs its
   server, and a browser for a UI. A library runs a small consumer program on its public API.
   Infrastructure as code runs a build plus what-if or a sandbox deploy. A skill or prompt runs a
   real agent. A criterion whose pass condition needs a reader's judgment, as pure docs do, is
   `judged` (decision 7). A pure refactor runs "no behaviour change" scenarios on the base and the branch,
   and keeps its tests as the Regression test.
2. Each criterion also names its Regression test, the test that guards the behaviour in CI, or
   `none`. A test result never counts as verification on its own.
3. The criteria table is `| ID | Scenario | Verification run | Regression test | Pass condition |`.
   The spec lint rejects a Verification run that is only a test-runner call, the old header, and
   a blank Regression test cell. It also requires a Public surface section, the Scenarios line, a
   scenario script as each built criterion's Verification run, and no slice whose `Files:` line
   names the scenario folder.
4. One Scenario runner runs the frozen scenarios at every risk tier: at spec time on the base, at
   each slice gate, in each fix cycle, and on the head before the PR. Its failing rows are the
   feedback to the builder and the fixer, and the reviewers read them in the `code-review` facts.
   At T0 the review loop reads the rows. At T1 and T2 one acceptance verifier (Sonnet at T1, Opus
   at T2) replaces the Haiku mechanical verifier of the factory ADR's decision 16, and reads each row against its pass condition, gives the `judged` verdicts, plants one
   defect per built criterion and reruns its scenario, and names the safety fact. A defect that
   survives sends the scenario back to the spec. T2 adds human review before merge.
5. `formalize-spec` writes the scenarios with the spec, as scripts `AC<n>-<slug>.ps1` in the
   verification skill's `scenarios/<id>-<slug>/` folder with `frozen.sha256`, and records the
   hash in the spec's Scenarios line. Each script declares its base result and runs red on the
   base for that reason before approval. On approval, `critique-spec` freezes the folder as the
   first commit of the build branch, made as a ref and pushed. No slice may change it: a wrong
   scenario is a spec change. The runner refuses a changed scenario, runs each one in a detached
   worktree with its own HOME, and prints one Evidence row per scenario. Each repo's runner
   meets this contract; `setup-factory` scaffolds it.
6. The PR body holds the runner's Evidence rows on the head, the base rows from the spec, the
   `judged` rows, and the full transcript in a collapsed block. It says that the evidence covers
   the acceptance criteria only. The spec's
   issue or work item gets a comment with the table, the key output lines and a link to the PR.
   Above about 60,000 characters, the full transcript moves into PR comments split by criterion.
   Screenshots are for visual surfaces only: on GitHub on an orphan `evidence` branch under
   `pr-<n>/`, on Azure DevOps through the PR attachments API and an `AttachedFile` relation on the
   work item.
7. Ready needs a PASS Evidence row per built criterion from the runner on the head, the spec's
   base rows, and a MET verdict on each `judged` criterion. A criterion's kind is a marker that
   ends its Scenario cell. `(after merge)` is exempt and gets its row on the issue after merge.
   `(attended: <why>)` is a run the user starts after Ready and before merge: it never blocks
   Ready, the PR stays a draft, and merge waits on its row. `(judged: <what the reader checks>)`
   has no script, and its row names who judged it, the passages read and the verdict.

## Consequences

- `to-pullrequest` stops before any forge call when a criterion has only a test result.
- The `code-review` Spec lens raises a built criterion with no PASS Evidence row on the head, or a
  `judged` criterion with no MET verdict, as a `spec` finding.
- Each repo gets its runner from `setup-factory`, and its scenarios from each spec.
- An approved spec leaves a pushed build branch whose first commit is its frozen scenarios.
  `/implement` checks that branch out.
- Open specs adopt the format at their next grilling. Merged work keeps its old evidence.

## Rejected alternatives

- Keep test results as evidence, as decision 1 allowed. Rejected: on jinyeow/hearth#32 the
  tests passed and nobody saw what the shipped binary did.
- Run the scenarios only at T1 and T2. Rejected: T0 changes ship the same artifacts, and running
  a scenario on the branch costs the builder little.
- Keep the evidence in the session or a run folder. Rejected: the PR and the issue are where a
  reviewer looks.
- Let the build design each Verification run after the code, with one `prove-it` verifier per
  criterion at T1 and T2. Rejected: the 2026-12-09 comparison found runs that proved impossible
  only at the end, self-reported evidence at T0, and runs a fix could move.
