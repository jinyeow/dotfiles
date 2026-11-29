# Skill ownership

Ownership is explicit by source directory. Skills are portable by default; runtime-native
skills are reserved for instructions that directly require one runtime's hooks, tools, state,
or orchestration surface. PR #63 changes only source layout, not skill classification.

## Portable (`ai-agents/skills/`)

This is the canonical home for runtime-neutral Agent Skills. It is projected to Claude Code,
Codex CLI, and Pi where each runtime is configured to load it. This includes `council`,
`project-brain` (the
`SessionStart` auto-injection hook is Claude-specific and stays a `claude/settings.json`
entry; the skill's resolve-and-read procedure itself is tool-agnostic), and the review and
fix skills: `code-review`, `refine-until-ready` and `fix-findings`, plus `pr-review`, which runs
`code-review` on someone else's PR and keeps its Azure DevOps posting scripts under `scripts/`
(their Pester tests live in `tests/`). Their read-only lens subagents
are scoped on Pi through `pi-subagents`' `tools:` frontmatter allowlist (the same grain as
Claude's named-tool allowlist); see `ai-agents/skills/_shared/lenses.md`. On Codex, the
`reviewer` and `fixer` role tables in `codex/config.toml` are description-only spawn guidance.
Per-role `sandbox_mode`, `developer_instructions` and `mcp_servers` are unsupported at
codex-cli 0.147.0, so enforcement is the orchestrating session's own top-level `sandbox_mode`,
which may itself be `workspace-write`. See `codex/README.md` ("Skills") for the schema
evidence. The orchestrator's findings-store write path on Codex hosts remains an open gap. `storm-research` is portable
too, as of #172 resolving the #95 spike below: its five expert-lens prompts and
citation-verifier fan-out need only parallel dispatch with distinct per-child prompts, no
per-child tool scoping. At the pinned `pi-subagents@0.60.0` this is `subagent({ workflowScript:
"return runs.all([...])" })` reusing the builtin `researcher` agent — the top-level
`tasks: [...]` call shape this note previously named was removed upstream at 0.41.0; see
`ai-agents/skills/storm-research/DISPATCH.md`. `walk-me-through-it`
is portable too, as of #91: its `~/.claude/learner-profile.md` path now resolves to the
runtime's own config home (`~/.claude/`, `~/.codex/`, `~/.pi/agent/`); its spec
lookup follows `docs/agents/issue-tracker.md`, and its project-brain resolution was already
portable. The skills vendored from
[mattpocock/skills](https://github.com/mattpocock/skills) (`ask-matt`, `grill-with-docs`, `grilling`,
`domain-modeling`, `implement`, `implement-spec`, `handoff` and the rest listed in `ai-agents/README.md`)
are portable as shipped upstream: they are unedited copies with upstream's `agents/openai.yaml` Codex
metadata, and their config lives in the repository's `docs/agents/`. `code-review` started from
upstream's copy and is now a local skill. The `cost-*` skills vendored from
[microsoft/azure-skills](https://github.com/microsoft/azure-skills) are portable as shipped too: unedited
copies that call Azure through the Azure CLI or an MCP server, with nothing runtime-specific. `critique-plan` is portable
too: it dispatches one isolated read-only subagent to critique a plan against `GLOSSARY.md` and the
ADRs, using `domain-modeling`'s `GLOSSARY-FORMAT.md`/`ADR-FORMAT.md` conventions. Marked trial in
`ai-agents/README.md`; adapted from [ayoubben18/ab-method](https://github.com/ayoubben18/ab-method)
(MIT). `setup-home-repo` is portable too: it
is user-invoked (`disable-model-invocation: true`) and uses only git and file operations, so it
has no runtime-specific mechanism. `project-brain`'s "New workspace" section names it as the
optional way to set up a Home Repo.

## Portable support (`ai-agents/skills/_shared/`)

Portable review support resources — `lenses.md`, `findings-schema.md`, `review-rubric.md`,
`reviewer-models.md`, `review-comments.md` — live here, projected alongside the skills above into every runtime's
skills directory (`code-review` and the other review skills reach it via `../_shared/<file>`,
resolved at the installed destination). Not a standalone skill (no `SKILL.md`).
`reviewer-models.md` documents only the Claude Code / Codex-MCP dispatch surfaces today — see
its own scope note.

A separate, unrelated `ai-agents/_shared/` (no `skills/` in the path) holds
`banned-ai-terms.txt`, the AI-reference hooks' wordlist, and `destructive-git-rules.json`, the
destructive-git guards' rules. It is not projected as a skill.

## Claude-native (`claude/skills/`)

The #78 audit (full reasoning: `reports/2026-08-07-skills-portability-audit.md` in the
dotfiles brain) re-derived each reason below from the current file content rather than
carrying forward the reasons written when this list was first drafted (some had gone
stale or were never quite right). **Desired end state: portable everywhere the underlying
capability makes sense** — every skill below is either already ticketed for migration or
blocked on a named, concrete dependency, not "fine as Claude-native" by default. Absence
of a ticket means not yet scoped, not "won't move."

The entries below describe a skill's current **technical dependency only** — what it
actually relies on today, with evidence — not a judgement about whether it's worth
migrating. That judgement is tracked per-skill by ticket, since it changes independently
of the technical facts (see the 2026-08-07 want-check round in the audit report).

**Blocked on an unresearched upstream mechanism** — the skill's core behavior needs a
capability that may not exist in Codex/Pi; confirming that is a prerequisite before a
migration ticket is even writable:

- `azure-boards-organiser` — depends on the per-skill `commands/` subfolder convention
  (`claude/README.md` → Skills, 13 files under `commands/`), documented only for Claude
  Code and unproven elsewhere. (Not just its config path or MCP tool names, which are
  themselves portable in concept — an earlier pass in this audit missed the `commands/`
  directory and wrongly called this one portable before catching the mistake.) Research
  spike: #94.

**Needs design work** — the skill's value depends on a Claude-only *convenience trigger*
(not a missing primitive), so portability needs a designed equivalent, not a spike:

- `router` — maps your own skills and defers the mattpocock flow to the portable `ask-matt`;
  it names Claude Code built-ins. Design ticket: #100.

**Portable candidates — migration ticket filed, not yet moved:**

- `fastmail` — only coupling is Claude Code's `mcp__fastmail__*` tool-name syntax in the
  prose; the Fastmail MCP server itself is portable in concept. Migration ticket: #92.

Claude-native skills are projected only to Claude Code, while portable skills are projected
there alongside them. If names collide, the Claude-native variant wins.

## Codex-native (`codex/skills/`)

Codex-native variants live here only when they must differ from a portable skill and win name
collisions during projection. The directory is currently empty. `setup.ps1` and `setup.sh` both
project it.

## Pi-native (`pi/skills/`)

Pi-native variants remain in the Pi runtime module and win name collisions over portable
skills during both Windows and Linux projection.

## Agents

Agent definitions under `ai-agents/agents/` are canonical source-owned definitions. They use
Claude Code's flat agent-file adapter and are projected only to `~/.claude/agents/`; the
directory is repository ownership, not cross-runtime projection. Installers recognize the
historical `ai-agents/shared/agents/` target only to safely migrate existing managed links.
Codex has no separate top-level agent directory, and Pi packages/extensions provide isolation.
