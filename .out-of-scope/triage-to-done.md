# Triage-to-done skill

There is no separate skill for the "70% wall": a discovery sweep into one list, core-path triage,
a fresh-session review and timeboxed fix passes.

## Why this is out of scope

The software factory chain already does each step:

- A definition of done comes first. `formalize-spec` writes acceptance criteria with commands or
  scenarios and pass conditions, and gate V in `ai-agents/AGENTS.md` makes them the bar for done.
- The fresh-session review is `code-review`. It starts each lens as a fresh-context subagent, with
  no context from the session that built the change.
- The timeboxed fix passes are `refine-until-ready`. Each cycle reviews, fixes what blocks and
  verifies again, and stops at a rail.
- Work that is too large for one session goes to `wayfinder`, which keeps one list of decision
  tickets on the issue tracker.

A new manual skill would repeat these steps outside the chain. The "Minimize manually-invoked
skills" rule in `ai-agents/AGENTS.d/authoring-agent-tooling.md` asks to fold such behaviour into a chain skill instead.

## Prior requests

- #108: "Add triage-to-done skill: escaping the 70% wall via core-path triage + fresh-session review"
