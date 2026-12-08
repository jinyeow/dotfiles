---
name: prove-it
description: Empirically prove a fix or feature works by diffing observed behavior between the base branch and the current branch. Sets how much proof a spec's risk tier needs, and is the verifier's method at T1 and T2. Use when the user wants proof a change works, not just an explanation of it.
---

Do not explain why the change should work. Show that it does, by running both versions and comparing what actually happens.

## Process

1. Identify the base branch (usually the PR base or `main`) and the current branch, and the specific behavior the change claims to fix or add.

2. Name the safety fact: the one fact that, if true, makes the change safe to merge (for example "no caller passes an empty name" or "nothing else reads this column"). The case in step 3 proves the behavior; the safety fact is what proves nothing else breaks.

3. Design a concrete case that exercises that behavior — a specific input, command, request, or test that a human could run and check by eye. Prefer an existing test or repro the user already described over inventing a new one.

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

When the change has a spec, its risk tier sets how much proof it gets:

- T0: no separate verifier. The builder's slice gate checks are the evidence: each acceptance criterion's scenario, run with the real tool built the way it ships, and its captured output on the branch. Run this skill on a T0 change only when someone asks for proof.
- T1: a separate verifier runs this skill on every acceptance criterion, on base and branch. Each criterion reaches proof level 5, reproduced by its scenario, and the safety fact reaches proof level 4 or 5.
- T2: as T1, and a human reviews the evidence before merge. The PR stays a draft until they have.

With no spec, there is no tier: run the process above as asked.

## As the verifier

At T1 and T2, `refine-until-ready` starts the verifiers. A verifier is a fresh-context subagent that writes only tests and evidence, never the change. Start one Haiku verifier for all the criteria with a mechanical pass condition, and one verifier per criterion that needs judgment, in parallel where the runtime allows. Name each one's model and effort:

| Pass condition | T1 | T2 |
|---|---|---|
| Mechanical: an exit code, exact output or a JSON field | Haiku 5.5 at medium | Haiku 5.5 at medium |
| Needs judgment | Sonnet 5.5 at medium | Opus 5.5 at medium |

On Codex CLI and Pi, use the runtime's cheapest model for a mechanical check and its strongest for judgment at T2.

Each verifier builds the artifact the way it ships (the published binary, the packaged script, the installed config), not the test host's in-process copy. For each of its criteria it sets up a fresh fixture, runs the criterion's scenario from the spec on base and on branch (steps 4 to 6), and compares the branch result with the pass condition. A test filter in the criterion is the regression guard: run it too, but its pass is not the criterion's. The verifier fixes nothing, and returns per criterion:

- a row: the criterion's ID, the command, the base result, the branch result, pass or fail, and the proof level;
- the scenario's captured output on base and branch: each command, what it printed and its exit code, and the files or state the pass condition says it must or must not change, checked before and after. For a surface a person checks, what the surface showed.

- A branch result that misses the pass condition is a failure, even when the tests are green.
- A criterion that passed on base and fails on branch is a regression.
- A command that cannot run is a failure with its error as the result, not a skip.

The rows and the captured output are the change's evidence. A pass or fail row with no output is not evidence. Each failure goes back to the builder as a blocking finding.

Never claim proof from reading the diff alone — proof means both versions were actually executed.

The output feeds `to-pullrequest`: the verifiers' rows and their captured output, or the before-and-after runs, become the Evidence section of the PR and of the issue or work item, and the safety fact, the consumers checked and the proof level become the Merge Danger blast radius.

The safety fact, the consumer list and the proof levels are adapted from the `blast-radius` skill in pstack by Lauren Tan (MIT).
