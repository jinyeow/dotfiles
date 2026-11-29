---
name: prove-it
description: Empirically prove a fix or feature works by diffing observed behavior between the base branch and the current branch. Use when the user wants proof a change works, not just an explanation of it.
disable-model-invocation: true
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

Never claim proof from reading the diff alone — proof means both versions were actually executed.

The output feeds `to-pullrequest`: the before-and-after runs become the Evidence section, and the safety fact, the consumers checked and the proof level become the Merge Danger blast radius.

The safety fact, the consumer list and the proof levels are adapted from the `blast-radius` skill in pstack by Lauren Tan (MIT).
