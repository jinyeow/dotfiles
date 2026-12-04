---
name: formalize-spec
description: "Turn the current conversation into a verifiable spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed, in the spec template."
disable-model-invocation: true
---

This skill takes the current conversation context and codebase understanding and produces a spec. Do NOT interview the user; just synthesize what you already know. The spec is a contract: every objective is verifiable, and every acceptance criterion names the command or surface that proves it.

The issue tracker and triage label vocabulary should have been provided to you. If not, tell the user to run `/setup-matt-pocock-skills`.

## Process

1. Explore the repo to understand the current state of the codebase, if you haven't already. Use the project's domain glossary vocabulary throughout the spec, and respect any ADRs in the area you're touching.

2. Sketch out the seams at which you're going to test the feature. Existing seams should be preferred to new ones. Use the highest seam possible. If new seams are needed, propose them at the highest point you can. The fewer seams across the codebase, the better - the ideal number is one.

Check with the user that these seams match their expectations.

3. Capture the baseline: run each command the acceptance criteria and the health floor use on the default branch, and record what it printed. A criterion whose command cannot run yet (it tests a feature that doesn't exist) records the failure it gives today.

4. Write the spec in [SPEC-TEMPLATE.md](SPEC-TEMPLATE.md). Every acceptance criterion has an ID, a scenario, a command or surface, and a pass condition. A one-way door needs the user's sign-off: ask for it and record it before you publish. If the conversation left a section open (no measurable objective, a criterion nobody can check), say which and ask: the spec is not done without it.

5. Publish the spec to the project issue tracker. Apply the `ready-for-agent` triage label - no need for additional triage.
