---
name: formalize-spec
description: "Turn the current conversation into a verifiable spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed, in the spec template."
disable-model-invocation: true
---

This skill takes the current conversation context and codebase understanding and produces a spec. Do NOT interview the user; just synthesize what you already know. The spec is a contract: every objective is verifiable, and every acceptance criterion names the Verification run that proves it: the tool as it ships, run in the criterion's scenario. Each built criterion gets its scenario script now, before any code: red on the base for the reason it declares, and frozen when the user approves the spec.

The issue tracker and triage label vocabulary should have been provided to you. If not, tell the user to run `/setup-factory`.

## Process

1. Explore the repo to understand the current state of the codebase, if you haven't already. Use the project's domain glossary vocabulary throughout the spec, and respect any ADRs in the area you're touching.

2. Sketch out the seams at which you're going to test the feature. Existing seams should be preferred to new ones. Use the highest seam possible. If new seams are needed, propose them at the highest point you can. The fewer seams across the codebase, the better - the ideal number is one.

Check with the user that these seams match their expectations.

3. Capture the baseline: run each command the acceptance criteria and the health floor use on the default branch, and record what it printed. A criterion whose command cannot run yet (it tests a feature that doesn't exist) records the failure it gives today.

4. Write the spec in [SPEC-TEMPLATE.md](SPEC-TEMPLATE.md). The Public surface section lists what the change ships: each command, file format, skill step or API, with its inputs, outputs and exit codes. Every acceptance criterion has an ID, a scenario in the form "Given <state>, when <trigger>", a Verification run, a Regression test (a test command, or `none`), and a pass condition (the then). A test-runner call alone is not a Verification run. A criterion the build does not run ends its Scenario cell with its kind marker: `(after merge)`, `(attended: <why>)` or `(judged: <what the reader checks>)`. Every other criterion is built, and its Verification run is its scenario script. A one-way door needs the user's sign-off: ask for it and record it before you publish. If the conversation left a section open (no measurable objective, a criterion nobody can check), say which and ask: the spec is not done without it.

5. Write the scenarios. They go in the repo's verification skill, in `scenarios/<id>-<slug>/`: the spec's issue number, or the ID the user gives, and a slug from its title. The skill's Scenarios section states the script contract and names the Scenario runner. If the repo has no runner, say so and tell the user to run `/setup-factory`.
   - Write one script `AC<n>-<slug>.ps1` per built criterion. It drives the Public surface in the criterion's scenario and checks the pass condition, and nothing more. Its first line is `# Base: red "<regex>"`, with the reason it fails on the base, or `# Base: same` when the base already passes it. Other files in the folder are helpers that the scripts share.
   - Write `frozen.sha256`: one `<sha256>  <path>` line per other file in the folder, subfolders and hidden files included, with the path relative to the folder, in path order, as `sha256sum` prints it.
   - Run the runner on the default branch head. Each row must be what its `Base` line declares: `RED` for `red`, `PASS` for `same`. Fix a scenario that gives another row, write `frozen.sha256` again, and run it again. Record the command and its rows in the Baseline.
   - Under the criteria table, write the line ``Scenarios: `<folder>/` sha256 `<sha256 of frozen.sha256>` ``, with the folder's path from the repo root.
   - Leave the folder as untracked files: create no branch and make no commit. `/critique-spec` freezes it on approval. Until then the folder exists only on this machine, so run the chain up to approval here.
6. Lint the spec: save it to a file in the OS temp directory and run `pwsh -NoProfile -File <this skill>/scripts/Test-SpecContract.ps1 -Path <file>`. Fix each rule it reports, or ask the user for a gap only they can close, and run it again until it prints `Lint: pass.`. The Change plan section stays empty for `/to-change-plan`. If the script cannot run (no PowerShell 7, or an execution policy blocks it), check the rules in [critique-spec step 1](../critique-spec/SKILL.md#1-lint-the-spec) yourself and say so; do not bypass the policy.

7. Publish the spec to the project issue tracker, with no triage label: `ready-for-agent` is the approval to build, and `/critique-spec` adds it only when the user approves the spec. When you are amending a spec, remove `ready-for-agent` if it carries it, because the amended spec needs approval again. A changed scenario is a spec change: write the folder again, with a new `frozen.sha256` and Scenarios line; if it already has a change plan, run `/to-change-plan` on it afterwards, as its "After a spec change" says.
