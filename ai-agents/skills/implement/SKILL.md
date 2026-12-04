---
name: implement
description: "Implement a piece of work based on a spec or set of tickets."
disable-model-invocation: true
---

Implement the work described by the user in the spec or tickets.

If the user passes a ticket reference, fetch it from the issue tracker and state its title before starting. If the reference is ambiguous, ask.

Before any other step, make sure the work will not land on the default branch:

1. Find the default branch with `git symbolic-ref --short refs/remotes/origin/HEAD` and strip the `origin/` prefix. If it is unset, stop and ask which branch is the default.
2. If the current branch is the default branch, branch off without asking. Name the branch `<type>/<ticket#>-<slug>`: a conventional-commit type, the ticket number, and a slug from the ticket or spec title. Drop `<ticket#>-` when there is no ticket.
   - In a normal clone, run `git checkout -b <branch>`.
   - In the bare-worktree layout (a sibling `.bare/`, or more than one entry in `git worktree list`; see [git-worktrees.md](../../AGENTS.d/git-worktrees.md)), run `git worktree add ../<branch-dir> -b <branch>`, with any `/` in the branch flattened for `<branch-dir>`, and do all further work in that worktree. A shell `cd` does not persist between Claude Code tool calls, so on Claude Code move with `EnterWorktree` and `path` set to the new directory. From a subagent whose working directory was pinned at launch, use `EnterWorktree` with `name` in place of `git worktree add`. On Codex CLI and Pi, use the runtime's own worktree or session primitive; if there is none and you cannot confirm that a `cd` persists, stop and ask the user to switch directories.

Call the Skill tool with "tdd" where possible, at pre-agreed seams.

Run typechecking regularly, single test files regularly, and the full test suite once at the end.

Once done, call the Skill tool with "code-review" to review the work.

Commit your work to the current branch.
