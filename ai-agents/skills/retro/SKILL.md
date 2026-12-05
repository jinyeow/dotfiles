---
name: retro
description: "Run the correction loop: mine a repo's history and sessions for repeated mistakes, group them into classes, and turn each class into a check at the highest layer that can catch it, one class per change."
disable-model-invocation: true
---

The user has asked for a **retro**. You turn repeated mistakes into checks, so the next agent cannot make them. Fix the environment, never just the one instance.

Call the Skill tool with `writing-for-agents` before you write any rule or skill text.

## Steps

1. **Mine the evidence.** Default to the current repo and session; the user may name others. Collect each mistake with its commit, file and line:
   - Reverts: `git log --grep='^Revert' --oneline`.
   - Fix commits: `git log --oneline -i --grep='fix\|stale\|dangling\|leftover\|typo'`, then read the diff of each one that fixed an agent's earlier change.
   - Review findings in the findings store ([`../_shared/findings-schema.md`](../_shared/findings-schema.md)): the same `blocking_criterion` or the same rule across runs.
   - The user's corrections in the session logs: the same correction given twice.
   - Workaround comments and lint suppressions: `git grep -n -i 'workaround\|hack\|do not remove\|noqa\|SuppressMessage'`.

2. **Group into classes.** A class is one mistake that happened at least twice, or once with a cost the user would not accept again. Name it as a rule a check could test, for example "a skill named in the instructions exists". Drop one-offs.

3. **Pick the highest layer for each class.** Go down this list and stop at the first layer that can hold it:
   1. Codebase: make the mistake impossible (a type, a single source, a deleted option).
   2. Static analysis: a lint rule, a test, a hook or a CI job.
   3. Verification: a case `prove-it` runs.
   4. Prose: a line in an instruction file.
   5. Human review.

   A mechanical mistake (a fixed pattern, a banned call, a file-location rule) never stops at prose. Read the repo's existing checks first: a check that exists but is unwired or broken is the finding.

4. **Present the classes** to the user, worst first: name, instances with their commits, chosen layer, and the check in one line. Build only what the user picks.

5. **Land each class as its own change.** One class per change, never mixed with a feature or another class.
   - Write the check and show it failing on the recorded mistake: run it in a detached worktree of the commit that introduced the mistake (`git worktree add --detach <dir> <sha>`, copy the check in), then on that commit's parent, where it must pass. If the mistake is still in the tree, the check failing on `HEAD` is the proof.
   - Fix the remaining instances, then show the check passing on the branch.
   - Delete the prose rule the check replaces.
   - Add or update the class's row in the rule-to-enforcer table under `## Gates` in the global AGENTS.md, with the enforcer and its layer.

6. **Report** each landed class: the check, the commit it failed on, the commit it passed on, and the prose it deleted.

## Other places to look

When the mining finds few classes, look at the session itself for environment gaps:

- **Navigation:** the agent took long to find a file; add a pointer from the file it read first.
- **Tool economy:** a tool call cost far more than its answer was worth.
- **Information access:** the agent lacked a log, a service or a doc it needed.
- **No-ops:** an instruction that changes no behaviour; delete it.

Instruction files load into every context, so keep them for pointers. Coding-standard judgement calls belong in what `code-review` enforces, since the reviewer has the least context pressure.
