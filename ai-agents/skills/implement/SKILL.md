---
name: implement
description: "Build a spec's change plan, or one ticket, as its single builder: each slice in order, test-first at the agreed seams, with the gate checks per slice, then review rounds, with the blocking findings fixed in this same session."
---

You are the builder: the only agent that writes code for this work. One builder carries a whole spec, from the first slice to the last review round, and lets compaction handle its context. Do not hand slices to fresh subagents. Separate specs may run in parallel, one builder each in its own worktree; the slices of one spec never do.

The input is a spec with a change plan (from `/formalize-spec` and `/to-change-plan`), a ticket, or work the user describes. If the user passes a reference, fetch it from the issue tracker and state its title before starting. If the reference is ambiguous, ask. The issue tracker should have been provided to you. If not, tell the user to run `/setup-factory`.

In an unattended run, the orchestrator gives you a deadline and runs step 4's review loop itself: after the slices and the full suite, report as step 5 says, then fix the findings it sends you, as `fix-findings` "Who fixes" says, and reply with what `fix-findings` returns. Never ask: where this skill says to ask, stop and report the question instead. At each slice and review round, check the time, and stop at the first boundary past the deadline with a report of where you are.

## 1. Branch off the default branch

Before any other step, make sure the work will not land on the default branch:

1. Find the default branch with `git symbolic-ref --short refs/remotes/origin/HEAD` and strip the `origin/` prefix. If it is unset, stop and ask which branch is the default.
2. If the current branch is the default branch, branch off without asking. When `/critique-spec` froze the spec's scenarios, the build branch exists already: find it by its `<id>-<slug>` ending, whatever its type prefix (`git fetch origin`, then `git branch -a --list '*/<id>-<slug>'`), and check it out. Otherwise name a new branch `<type>/<ticket#>-<slug>`: a conventional-commit type, the ticket number, and a slug from the ticket or spec title. Drop `<ticket#>-` when there is no ticket. This step is the only one that checks out the build branch or creates its worktree.
   - In a normal clone, run `git checkout <branch>` for the build branch, or `git checkout -b <branch>` for a new one.
   - In the bare-worktree layout (a sibling `.bare/`, or more than one entry in `git worktree list`; see [git-worktrees.md](../../AGENTS.d/git-worktrees.md)), run `git worktree add ../<branch-dir> <branch>` for the build branch, or `git worktree add ../<branch-dir> -b <branch>` for a new one, with any `/` in the branch flattened for `<branch-dir>`, and do all further work in that worktree. A shell `cd` does not persist between Claude Code tool calls, so on Claude Code move with `EnterWorktree` and `path` set to the new directory. From a subagent whose working directory was pinned at launch, use `EnterWorktree` with `name` in place of `git worktree add`. On Codex CLI and Pi, use the runtime's own worktree or session primitive; if there is none and you cannot confirm that a `cd` persists, stop and ask the user to switch directories.

## 2. Read the contract

Read the spec of record, not the chat: the objective, non-goals, acceptance criteria, baseline, health floor and change plan. A ticket, or a spec whose change plan has one line, is one slice.

Build only what the slices ask for. The non-goals are out of bounds, and so is anything no slice needs: no extra features, refactors, renames or fixes on the side. Note what you notice in passing as a follow-up for the final report.

When you need facts (code elsewhere in the repo, external docs), send a read-only research subagent and name its model and effort, as `AGENTS.md` requires. It returns conclusions, not file dumps.

## 3. Build each slice in order

For each slice of the change plan, in order:

1. Call the Skill tool with "tdd" at the seams the spec agreed, where possible.
2. Run typechecking and single test files as you go.
3. Before committing the slice, run its gate checks:
   - the Regression tests of the acceptance criteria it carries pass;
   - the health floor commands show no new failure or warning against the spec's baseline;
   - a pin slice adds tests only, and they pass on the code as it is;
   - a tidy slice changes no behaviour, so the existing tests, the pin slice's among them, pass unchanged.
4. Check the slice's diff touches only the files its `Files:` line names. A change outside them is a plan change: stop and report it, or in an attended session ask whether to amend the plan.
5. Commit the slice on its own, with a conventional commit message that names the slice and its acceptance criteria.
6. Run the Scenario runner on the slice's commit. Each built criterion the slice carries must have a PASS row. A FAIL row is feedback: read its transcript, fix the code in a new commit for the slice, and run it again. Never change a scenario: a wrong scenario is a spec change, so stop and report it.

If a slice cannot pass its gate checks without going beyond its scope, stop and report which check fails and why. Do not widen the slice.

When you are stuck (the same check still fails after two attempts at different fixes, or a design choice comes up that the spec leaves open and that changes none of its objective, criteria or scope), dispatch a read-only advisor subagent on Fable 5.2 at medium. Give it the spec, the slice, the failing output and what you tried; it returns advice and edits nothing. Call the advisor at most twice per spec. If its advice does not unblock you, stop and report.

After the last slice, run the full test suite once.

## 4. Review, verify and fix

Call the Skill tool with "refine-until-ready" with `--cap 3`, on the branch against the default branch. You are its fixer: review and verify findings come back to you, and you fix them in this session, as `fix-findings` "Who fixes" says. Leave non-blocking findings unfixed and pre-existing ones for follow-up issues, as the review rubric says. If a rail stops the loop, stop and report it.

The spec's risk tier sets how deep the loop verifies, as `prove-it` "Depth by risk tier" says. At every tier, the Scenario runner's rows on the head are the evidence, and each FAIL row comes back to you as a blocking finding. At T1 and T2 the acceptance verifier also checks the rows, gives the `judged` verdicts and plants one defect per built criterion. A criterion marked `after merge` or `attended` gets no run from the build: list it as pending.

## 5. Report

Report the branch, the slices committed with their acceptance criteria, the evidence for each criterion, the review outcome, and the follow-ups you noted. At T2, say that a human must review the evidence before merge, and open any PR as a draft. With an `attended` criterion pending, open any PR as a draft too, and name the criterion: merge waits on its Evidence row. Do not close the spec or its tickets: they close when the change merges.
