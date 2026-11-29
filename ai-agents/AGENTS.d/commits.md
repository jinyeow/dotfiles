# Commits

Applies when you commit ticketed work inside a git repo. Skip it for a one-off edit with no ticket.

- Finish and commit each ticket task before you start the next one.
- Inside one task, split the work into logical commits, for example one per repo or one per functional area. A logical commit is the smallest change that leaves the tree green (it builds and its tests pass) and makes sense on its own; a long task becomes several of them, not one large commit.
- Don't commit a red tree to checkpoint. In jj nothing is lost, since the working copy is snapshotted; in git, leave an unfinished unit uncommitted in its worktree with a `handoff` note. The one exception is an ephemeral environment that can be reclaimed, such as a cloud session: there, push the unfinished work as a clearly marked draft commit on the branch, and squash it into a logical commit before the PR.
- Never bundle two tasks into one commit.
- Each commit follows the conventional-commit rule in [`AGENTS.md`](../AGENTS.md).
