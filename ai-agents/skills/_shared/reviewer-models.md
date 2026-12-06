# Reviewer and fixer models

Shared by `code-review`, `fix-findings` and `refine-until-ready`. It sets which models the review
and fixer subagents run on, and how a review calls Codex read-only. When a second opinion from
another model runs, and how its approval works, is set in `AGENTS.md` → "Second opinions from
another model".

Scope: the model aliases below are Claude Code's subagent aliases, and the call shape is a shell
call to the `codex` CLI. On Codex CLI, the `[agents]` defaults in `codex/config.toml` set the
model and effort of every subagent, lenses and fixers included. Pi selects models through its own
defaults; no equivalent pin is defined for it yet. A Codex CLI host has no external Codex to call,
so it skips the Codex second opinion.

## Reviewer models

On Claude Code, lens and validation subagents run on `sonnet` or `opus`. A standalone
`code-review` may run them on `fable` for a light pass. Under `refine-until-ready` they never run on
`fable` unless the user asks.

### Escalation to `opus`

Use `opus`, never `sonnet` or `fable`, for these seats:

- The lens that covers a change to RBAC, PIM or other role and permission assignments, to
  production configuration, or to what runs automatically (pipeline triggers, schedules,
  conditions, branch policies, build validation). This is usually Security or Pipelines.
- A validator batch that holds a multi-part claim a lens rated HIGH or MED: a claim with more
  than one separate fact that needs its own check, for example "the trigger fires on merge" and
  "the connection has no approval check". Use the lens's rating here, because the validator has
  not rated the claim yet.
- Every tie-break validator.

Record each seat's model in the report.

## Fixer pin

This is the single home for fixer-subagent model selection. It applies to `fix-findings`'s fixer
children (also when `refine-until-ready` runs it), and to any other seat whose child applies and
commits code rather than only reviewing (for example a council seat asked to implement).

- Default: `sonnet`. `haiku` is fine for a fully specified single-hunk edit. `opus` for a hard
  fix or one that needs more judgement than Sonnet gives. Never `fable`.
- The pin names tiers, not builds. Each alias resolves to whatever build Claude Code currently
  ships under that name, so do not ask for or record a point version.

## Codex call shape

Codex 0.174.0 has no MCP server mode, so a review calls the `codex` CLI through the shell. Run it in
the background, in parallel with the lenses, with the read-only posture on the command line:

```
codex exec --sandbox read-only -c approval_policy=never -c model_reasoning_effort=medium \
  --ephemeral -o <report file> - < <prompt file>
```

The prompt file holds the lens briefs, the rubric and the diff command. `-o` writes Codex's last
message, its findings, to the report file. `-` reads the prompt from stdin, which keeps a long
brief off the command line. Raise `model_reasoning_effort` only when the user asks.
