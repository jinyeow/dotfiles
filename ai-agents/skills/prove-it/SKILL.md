---
name: prove-it
description: Empirically prove a fix or feature works by diffing observed behavior between the base branch and the current branch. Sets how much proof a spec's risk tier needs, and is the acceptance verifier's method at T1 and T2. Use when the user wants proof a change works, not just an explanation of it.
---

Do not explain why the change should work. Show that it does, by running both versions and comparing what actually happens.

## Process

1. Identify the base branch (usually the PR base or `main`) and the current branch, and the specific behavior the change claims to fix or add.

2. Name the safety fact: the one fact that, if true, makes the change safe to merge (for example "no caller passes an empty name" or "nothing else reads this column"). The case in step 3 proves the behavior; the safety fact is what proves nothing else breaks.

3. Design a concrete case that exercises that behavior: a Verification run, the artifact as it ships driven through its public surface with a specific input, command or request that a human could run and check by eye. Prefer the spec's scenario or a repro the user already described over inventing a new one. A test that calls the code in-process is a regression guard, never this case. For a pure refactor, the case is a "no behaviour change" scenario: the same run on the base and the branch gives the same output.

4. Run the case against the base branch first (`git stash` / `git worktree` / checkout, whichever fits the repo) and capture the actual output.

5. Run the same case against the current branch and capture the actual output.

6. Present both outputs side by side and state plainly whether they differ in the way the change claims. If they don't — the fix doesn't do what it's supposed to — say so; do not soften a null result into a partial win.

7. Check the safety fact against the consumers a text search misses. For each that applies, say what you checked and what you found:
   - serialized and wire formats: JSON and API contracts, Bicep/ARM outputs, pipeline variables;
   - stored data: database columns, files, caches written by an older version;
   - names built at run time: config and app-setting keys, feature flags, reflection, `Invoke-Expression`, dynamic property access;
   - other readers of the same data: other repos, languages, pipelines, scheduled jobs.

8. State the proof level the safety fact reached, the highest that applies:
   1. Asserted: someone said so.
   2. Read: the code says so.
   3. Searched: no other consumer found, including the list in step 7.
   4. Tested: a test that fails without the change passes with it.
   5. Reproduced: the behavior was observed in the running app or a real environment.

9. If no single case can prove it (behavior is probabilistic, environment-dependent, or hard to isolate), say so explicitly and propose the closest verifiable substitute rather than asserting proof you don't have.

## Depth by risk tier

When the change has a spec, the Scenario runner runs its frozen scenarios at every tier: at spec time on the base, at each slice gate on the slice's commit, in each fix cycle of `refine-until-ready` on the new head, and on the head before `to-pullrequest` opens the PR. Its Evidence rows are the evidence. Each FAIL row is feedback: the builder reads it at the slice gate, and in a fix cycle it is a blocking finding. The tier sets who checks the rows:

- T0: the review loop. Run this skill on a T0 change only when someone asks for proof.
- T1: the review loop and one acceptance verifier (below), and the safety fact reaches proof level 4 or 5.
- T2: as T1, with the acceptance verifier on a stronger model, and a human reviews the evidence before merge. The PR stays a draft until they have.

At every tier, a criterion marked `after merge` or `attended` gets no run from the build. An `after merge` criterion gets its Evidence row on the issue after merge. An `attended` criterion gets its Evidence row from a run the user starts after Ready and before merge. A `judged` criterion has no scenario: at T1 and T2 the acceptance verifier gives its verdict, and at T0 the `code-review` Spec lens does.

With no spec, there is no tier: run the process above as asked.

## As the acceptance verifier

At T1 and T2, `refine-until-ready` starts one acceptance verifier on cycle 1: a fresh-context subagent on Sonnet 5.5 at medium at T1, or Opus 5.5 at medium at T2. On Codex CLI and Pi, use the runtime's strongest model at T2. It edits neither the change nor a scenario, and it reruns no scenario for evidence. It does four things:

1. It reads each Evidence row and its transcript against the criterion's pass condition, and flags a scenario that passes for the wrong reason.
2. It gives the verdict on each `judged` criterion, MET or NOT MET, and names who judged it and the passages it read.
3. For each built criterion, it plants one defect in the change: in a temporary detached worktree of the head, it makes one edit that breaks what the criterion checks and commits it. It runs the Scenario runner on that commit, records `killed` when the criterion's row is not PASS and `survived` when it is, with the edit, and removes the worktree.
4. It names the safety fact and the proof level it reached (steps 2, 7 and 8) for the PR's Merge Danger section.

It returns one line per criterion: its ID, its Evidence row or verdict, and for a built criterion the planted edit with `killed` or `survived`. It skips the criteria marked `after merge` or `attended`.

- A row that misses the pass condition is a failure, even when the tests are green.
- A scenario that passes for the wrong reason is a failure.
- A NOT MET verdict is a failure.
- A survivor is a failure: the scenario misses the defect, so it goes back to the spec, since no slice may change it.

Each failure goes back to the builder as a blocking finding, with lens `spec` and origin `introduced`.

Never claim proof from reading the diff alone — proof means both versions were actually executed.

The output feeds `to-pullrequest`: the before-and-after runs, or the runner's rows and the `judged` verdicts, become the Evidence section, and the safety fact, the consumers checked and the proof level become the Merge Danger blast radius.

The safety fact, the consumer list and the proof levels are adapted from the `blast-radius` skill in pstack by Lauren Tan (MIT).
