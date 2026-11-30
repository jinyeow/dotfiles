# Workspace wiki in planning

Applies only when the session's workspace has a Home Repo wiki. Planning work keeps
rediscovering facts the wiki already holds, such as where a service's network rules live, and
facts found while planning end up only in a spec or the conversation. This file closes both gaps.

## Find the wiki

1. Read `~/.claude/project-brain/brains.json` and pick the entry whose `scope` is the longest
   ancestor of the current directory.
2. When that entry's `path` is `<scope>/gateroom/brain`, the Home Repo is `<scope>/gateroom/` and
   the wiki is its `wiki/` folder.
3. Use the wiki only when `wiki/index.md` exists. With no matching entry, another path, or no
   `index.md`, skip the rest of this file.

Read the wiki's schema file (`wiki/AGENTS.md` or `wiki/CLAUDE.md`) before you read or write
pages. It sets the page types, the front matter and the log format. When the wiki has no schema
file, read it but ask before you write to it.

## Before planning

Planning means grilling a plan or design, writing a spec, splitting work into tickets, or drafting
a design. Before the first question or draft, read `wiki/index.md` and open the pages that bear on
the task. Treat what they say as known facts: do not ask the user for them, and cite the page when
a decision rests on one. When a page disagrees with the code or the user, say so and trust what
you observe now.

## After planning

A durable fact stays true after this work ends: where something lives, a layout or naming
convention, a gotcha, a constraint. Status, plans, and anything only this task needs are not
durable facts. A decision with rejected alternatives goes in an ADR, not the wiki.

At the end of the planning session, list the durable facts it surfaced that the wiki does not
hold yet, in one question, each with the page it would go on. On the user's yes:

1. Ingest each fact the way the schema's ingest operation says: update an existing page, or add
   a page and list it in `wiki/index.md`.
2. Leave the wiki's hand-written rules section as it is.
3. Append an entry to `wiki/log.md` in the schema's log format.
4. Commit in the Home Repo: `git -C <home repo> add -- wiki`, then `git -C <home repo> commit`
   with a conventional message.

Write nothing without that yes. Never put secrets in the wiki.
