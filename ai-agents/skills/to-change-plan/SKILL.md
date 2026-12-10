---
name: to-change-plan
description: Break a spec, plan, or the current conversation into a change plan, an ordered stack of small slices that are each reviewable and revertible on their own, with tidying apart from behaviour. For a spec, the plan goes in the spec's Change plan section for one builder to run in order; for work with no spec, each slice is published as a ticket with its blocking edges.
disable-model-invocation: true
---

# To Change Plan

Break a spec, plan, or conversation into a **change plan**: an ordered stack of slices that one
builder works through in order, each small enough to review and revert on its own.

The issue tracker and triage label vocabulary should have been provided to you. If not, tell the user to run `/setup-factory`.

## Process

### 1. Gather context

Work from whatever is already in the conversation context. If the user passes a reference (a spec path, an issue number or URL) as an argument, fetch it and read its full body and comments.

### 2. Explore the codebase (optional)

If you have not already explored the codebase, do so to understand the current state of the code. Slice titles should use the project's domain glossary vocabulary, and respect ADRs in the area you're touching.

Look for opportunities to prefactor the code to make the implementation easier. "Make the change easy, then make the easy change."

### 3. Draft the slices

<slice-rules>

- A slice does one thing. A tidy slice changes structure only, a behaviour slice changes behaviour only, and a cleanup slice removes what the behaviour slices made dead. Tidy slices come first.
- When a tidy slice restructures code that no test covers, a pin slice comes right before it: tests only, which pass on the code as it is and fix the behaviour the tidy must keep. The tidy slice is then proven by them.
- A slice ships its own tests and the checks of the acceptance criteria it carries, by ID.
- A slice leaves the build and the health floor green, so it can be reverted alone.
- A slice is cut for review and rollback. How much fits in one context window plays no part: one builder runs the whole stack, and compaction handles its context.
- About 100 changed lines is the default size. A slice over about 400 lines or about 10 files states why it cannot be split.
- A behaviour slice cuts a narrow but complete path through every layer it needs (schema, API, UI, tests), so it is verifiable on its own.

</slice-rules>

Order the stack so each slice depends only on the slices before it.

**Wide refactors are the exception to vertical slicing.** A **wide refactor** is one mechanical change (rename a column, retype a shared symbol) whose **blast radius** fans across the whole codebase, so a single edit breaks thousands of call sites at once and no vertical slice can land green. Don't force it into one slice; sequence it as **expand–contract**. First expand: add the new form beside the old so nothing breaks. Then migrate the call sites over in batches sized by blast radius (per package, per directory), each batch its own slice after the expand, keeping CI green batch to batch because the old form still exists. Finally contract: delete the old form once no caller remains. When even the batches can't stay green alone, keep the sequence but say so in the plan; green is promised only after the last batch.

### 4. Quiz the user

Present the stack as a numbered list. For each slice, show:

- its kind (`pin`, `tidy`, `behaviour` or `cleanup`) and a short title;
- the acceptance criteria it carries;
- its expected size, and the reason when it is over the default;
- the files or globs it may touch.

Ask the user:

- Does the granularity feel right? (too coarse / too fine)
- Is each slice one thing, with tidying kept apart from behaviour?
- Should any slices be merged, split or reordered?

Iterate until the user approves the stack.

### 5. Record the plan

**From a spec:** write the approved stack into the spec's `## Change plan` section, one slice per line in the form `N. [kind] title (AC IDs)`, each followed by an indented `Files:` line naming the files or globs it may touch, replacing what was there. No `Files:` line names the spec's scenario folder: the scenarios are frozen, and a wrong scenario is a spec change for `/formalize-spec`. Update the spec of record in place: the issue body on a real tracker, or the spec file for local files. Do not open a ticket per slice: one builder runs the stack with `/implement`.

**After a spec change:** when `/formalize-spec` amends a spec that already has a change plan, run this skill again on that plan. Keep the slices already committed as they are, renumber nothing before them, and redraw the rest against the amended spec. Then run `/critique-spec` again, so its lint checks that the plan still carries every criterion.

**With no spec** (a plan, a `techdebt` finding set, a conversation): publish one ticket per slice to the configured tracker, so `/implement` can pick each one up. Each ticket names the slices that **block** it: the ones before it in the stack that it truly depends on.

- **Local files** → write one file per ticket under `.scratch/<feature-slug>/issues/<NN>-<slug>.md`, numbered from `01` in stack order. Use the per-ticket file template below: one ticket per file, never a single combined file.
- **A real issue tracker (GitHub, Linear, …)** → publish one issue per ticket in stack order, so each ticket's blocking edges can reference real identifiers. Use the platform's native blocking relationship where it has one; otherwise set each ticket's "Blocked by" to the blocking issues. If the source was an existing issue, make each ticket its sub-issue (tracker doc's operation). Apply the `ready-for-agent` triage label unless instructed otherwise.

The **frontier** is any ticket whose blockers are all done. For a purely linear stack that means top to bottom.

Do NOT close any parent issue, and change a spec of record only in its Change plan section.

<local-ticket-template>

# <NN>: <Slice title>

**Kind:** tidy | behaviour | cleanup

**What to build:** the end-to-end behaviour this slice makes work, from the user's perspective, not a layer-by-layer implementation list. A tidy slice says what structure changes and that behaviour does not.

**Blocked by:** the numbers/titles of the tickets that gate this one, or "None (can start immediately)".

**Status:** ready-for-agent

- [ ] Acceptance criterion 1, with the Verification run that checks it
- [ ] Acceptance criterion 2, with the Verification run that checks it

</local-ticket-template>

<issue-template>

## Parent

A reference to the parent issue on the tracker (if the source was an existing issue, otherwise omit this section).

## Kind

tidy, behaviour or cleanup.

## What to build

The end-to-end behaviour this slice makes work, from the user's perspective, not layer-by-layer implementation.

## Acceptance criteria

- [ ] Criterion 1, with the Verification run that checks it
- [ ] Criterion 2, with the Verification run that checks it

## Blocked by

- A reference to each blocking ticket, or "None (can start immediately)". Omit this section when blockers were set as native edges.

</issue-template>

In any form, avoid specific file paths or code snippets: they go stale fast. Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.
