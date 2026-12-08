---
name: formalize-spec
description: "Turn the current conversation into a verifiable spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed, in the spec template."
disable-model-invocation: true
---

This skill takes the current conversation context and codebase understanding and produces a spec. Do NOT interview the user; just synthesize what you already know. The spec is a contract: every objective is verifiable, and every acceptance criterion names the command or surface that proves it.

The issue tracker and triage label vocabulary should have been provided to you. If not, tell the user to run `/setup-factory`.

## Process

1. Explore the repo to understand the current state of the codebase, if you haven't already. Use the project's domain glossary vocabulary throughout the spec, and respect any ADRs in the area you're touching.

2. Sketch out the seams at which you're going to test the feature. Existing seams should be preferred to new ones. Use the highest seam possible. If new seams are needed, propose them at the highest point you can. The fewer seams across the codebase, the better - the ideal number is one.

Check with the user that these seams match their expectations.

3. Capture the baseline: run each command the acceptance criteria and the health floor use on the default branch, and record what it printed. A criterion whose command cannot run yet (it tests a feature that doesn't exist) records the failure it gives today.

4. Write the spec in [SPEC-TEMPLATE.md](SPEC-TEMPLATE.md). Every acceptance criterion has an ID, a scenario in the form "Given <state>, when <trigger>", a command or surface, and a pass condition (the then). The command or surface runs the real tool, built the way it ships, from a fresh fixture, as the template says; a test filter may sit beside it, never in its place. A one-way door needs the user's sign-off: ask for it and record it before you publish. If the conversation left a section open (no measurable objective, a criterion nobody can check), say which and ask: the spec is not done without it.

5. Lint the spec: save it to a file in the OS temp directory and run `pwsh -NoProfile -File <this skill>/scripts/Test-SpecContract.ps1 -Path <file>`. Fix each rule it reports, or ask the user for a gap only they can close, and run it again until it prints `Lint: pass.`. The Change plan section stays empty for `/to-change-plan`. If the script cannot run (no PowerShell 7, or an execution policy blocks it), check the rules in [critique-spec step 1](../critique-spec/SKILL.md#1-lint-the-spec) yourself and say so; do not bypass the policy.

6. Publish the spec to the project issue tracker, with no triage label: `ready-for-agent` is the approval to build, and `/critique-spec` adds it only when the user approves the spec. When you are amending a spec, remove `ready-for-agent` if it carries it, because the amended spec needs approval again; if it already has a change plan, run `/to-change-plan` on it afterwards, as its "After a spec change" says.
