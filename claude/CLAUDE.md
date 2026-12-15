# Claude Code — global user instructions

@~/.claude/AGENTS.md

The shared coding conventions live in `ai-agents/AGENTS.md` (imported above), so Claude Code and
Codex CLI follow the same rules. Everything below is Claude-specific.

## Code intelligence tools

Route by capability and language; see `ai-agents/AGENTS.md` → "Code navigation" for the portable principle behind this split. Check `claude plugin list` before assuming the built-in `LSP` tool covers a given language, since its supported set is whatever plugin that command shows enabled.

- Reading `.cs`/`.lua` files: prefer the built-in `LSP` tool (go-to-definition,
  find-references, hover, symbol overview, call hierarchy).
- Reading other languages, and all edits: use `rg`, Read and Edit. The built-in `LSP` tool
  has no edit operations. After a cross-file rename, run `rg` for the old name to confirm
  that no reference is left.

## Auto-memory

Auto-memory is off (`autoMemoryEnabled: false` in `settings.json`). When I ask you to remember
something, write it to its durable home per `AGENTS.md` → "Memory system boundaries", and say
where you put it.

## Subagent Orchestration

See `AGENTS.md` → "Subagent Orchestration" for the tool-agnostic parallel-dispatch default; the rest below is Claude Code-specific.

- **Plan → implement → review loop**. Non-trivial changes run this loop, each stage dispatched to a fit-for-purpose subagent: **plan** — a Fable subagent is fine; **implement** — Opus or Sonnet subagents, never Fable; **review** — a Fable subagent for a light pass, or the `council` skill for a thorough one. Council and fixer seat model selection is centralized in [`ai-agents/skills/_shared/reviewer-models.md`](../ai-agents/skills/_shared/reviewer-models.md). The **`refine-until-ready`** loop reviews on **Opus or Sonnet, never Fable unless I explicitly ask**; its `fix-findings` children stay pinned per that same doc's Fixer pin section.
- **Model to task**. Fable for judgement work: planning, design, review, decisions. Sonnet for execution. Opus for reviews, refactors, or execution that needs more judgement than Sonnet gives. For effort on routine execution, run Sonnet at `high`, stepping down to `medium` where quality holds; reserve `xhigh`/`max` for hard or agentic coding, or when correctness outweighs cost. Prefer per-task `/effort` over a model downgrade for routine work.
- **No reasoning extraction in subagent prompts**. Lever-5 prompting hygiene applies to every subagent prompt you write: never demand its private step-by-step reasoning (a standing 'explain your reasoning step by step' can trip a `reasoning_extraction` refusal on Fable, Opus and Sonnet alike); ask for short rationale + assumptions + evidence instead. See `AGENTS.md` → "Prompting downstream models" for the full lever set.
- **Lock the contract first**. Fix shared schemas/signatures and assign non-overlapping files before fanning out.
- **Orchestrator mode dispatch**. Rule text is in AGENTS.md → "Subagent Orchestration"; only Claude mechanics here. Pass `model:` on every `Agent` call (`haiku`, `sonnet`, `opus`; `fable` for a plan or light-review seat only). `Agent` also takes `effort:`; pass it when this file or a skill names a level for the task (the Sonnet levels under "Model to task", for example). Without it, Claude subagents (custom or built-in, including `Explore` and `general-purpose`) inherit the session effort. Research and verification go to `Explore` or `general-purpose` on Sonnet or Haiku; fixes follow the Plan → implement → review pins above; every seat gets short-rationale prompts per "No reasoning extraction in subagent prompts".
- **No writes to shared files without a merge step**.
- **Clean up factory runs in cloud sessions**. When you start a factory run as a cloud session with `create_session`, archive that session with `archive_session` once its PR has merged and its issue has closed. Check the PR's `merged` field and the issue's state first. If the run's head branch is still on the remote and you cannot delete it, name it for me to delete.

## Second opinion: Claude Code mechanics

The rule is in `AGENTS.md` → "Second opinions from another model". On Claude Code the usual
second opinion is Codex CLI, called read-only with `codex exec` (`reviewer-models.md`).
`code-review` offers it when `codex` is on `PATH`, including when `refine-until-ready` runs `code-review`. Council
includes Codex only with explicit `--codex`. When a run uses Codex,
report it visibly in the run summary.

## Local machine-specific context
@~/.claude/CLAUDE.local.md
