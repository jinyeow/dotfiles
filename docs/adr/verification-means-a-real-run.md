# Verification means a real run of the shipped artifact

## Status

Accepted (2026-12-08). Supersedes the "command or scenario" wording of decision 1 in
[`software-factory-principles-and-gates.md`](software-factory-principles-and-gates.md).

## Context

Decision 1 of the factory ADR asks for a verification surface per acceptance criterion: a
command or a scenario, with a pass condition. A test-runner call met that wording. On
jinyeow/hearth#32 each criterion named a `dotnet test --filter` call, the spec lint passed it, and
the verifiers ran those filters. Nobody ran the shipped `hearth` binary until the user asked.
Tests can call the code in-process, run in a sandbox the shipped artifact never sees, and check
less than the pass condition asks. The evidence also stayed in the session, so a reviewer of the
PR or the issue could not see what the tool printed.

## Decision

1. Each acceptance criterion has a Verification run: the artifact as it ships, driven through its
   public surface, in a scenario. A CLI runs its published binary. A service or web app runs its
   server, and a browser for a UI. A library runs a small consumer program on its public API.
   Infrastructure as code runs a build plus what-if or a sandbox deploy. A skill or prompt runs a
   real agent. With no runnable surface (pure docs), the spec says so and names the closest
   substitute. A pure refactor runs "no behaviour change" scenarios on the base and the branch,
   and keeps its tests as the Regression test.
2. Each criterion also names its Regression test, the test that guards the behaviour in CI, or
   `none`. A test result never counts as verification on its own.
3. The criteria table is `| ID | Scenario | Verification run | Regression test | Pass condition |`.
   The spec lint rejects a Verification run that is only a test-runner call, the old header, and
   a blank Regression test cell.
4. Every risk tier attaches Verification run evidence. At T0 the builder runs the scenarios on the
   branch. At T1 an independent verifier runs them on base and branch. T2 adds human review
   before merge.
5. Scenarios live in the target repo's verification skill, as its scenario command, run in CI
   where they can, and are listed in its feature map. The scenario command prints the transcript
   that is the evidence.
6. The PR body holds the evidence table and the full transcript in a collapsed block. The spec's
   issue or work item gets a comment with the table, the key output lines and a link to the PR.
   Above about 60,000 characters, the full transcript moves into PR comments split by criterion.
   Screenshots are for visual surfaces only: on GitHub on an orphan `evidence` branch under
   `pr-<n>/`, on Azure DevOps through the PR attachments API and an `AttachedFile` relation on the
   work item.
7. Ready needs a Verification run row per criterion from the branch, plus the base run at T1 and
   T2. A criterion marked `after merge` is exempt and gets its row on the issue after merge. A
   criterion marked `attended` is a run the user starts after Ready and before merge: it never
   blocks Ready, the PR stays a draft, and merge waits on its row.

## Consequences

- `to-pullrequest` stops before any forge call when a criterion has only a test result.
- The `code-review` Spec lens raises a criterion with no Verification run row as a `spec` finding.
- Each repo gets its first scenarios through the first spec that needs them, as a pin slice.
- Open specs adopt the format at their next grilling. Merged work keeps its old evidence.

## Rejected alternatives

- Keep test results as evidence, as decision 1 allowed. Rejected: on jinyeow/hearth#32 the
  tests passed and nobody saw what the shipped binary did.
- Run the scenarios only at T1 and T2. Rejected: T0 changes ship the same artifacts, and running
  a scenario on the branch costs the builder little.
- Keep the evidence in the session or a run folder. Rejected: the PR and the issue are where a
  reviewer looks.
