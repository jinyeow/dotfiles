# AI agent resources

This directory owns portable agent resources. Runtime-native skills live in their runtime
modules, and ownership is expressed by the directory rather than inferred from skill prose:

- `skills/` — portable (agent-agnostic) skills projected to supported runtimes, including
  `skills/_shared/` — the projected review-support contract (`lenses.md`,
  `findings-schema.md`, `review-rubric.md`, `reviewer-models.md`, `review-comments.md`) shared by
  `code-review`, `refine-until-ready`, `fix-findings` and `pr-review`, all of which are portable
  skills under `skills/` too.
- `_shared/` — holds `banned-ai-terms.txt`, the wordlist the AI-reference hooks read, and
  `destructive-git-rules.json`, the rules the destructive-git guards read. The installers link
  or copy the wordlist beside each runtime's hook; only Codex gets a copy of the rules file, and
  the Claude and Pi guards read it from the repository. Not a skill and not projected; unrelated
  to `skills/_shared/`.
- `agents/` — the source of truth for current user-scope agent definitions, projected to
  Claude Code.

How to use these skills and agents together, from a spec to a draft PR, is in
[`../docs/agents/software-factory.md`](../docs/agents/software-factory.md).

Claude-native skills and projected support content live in `../claude/skills/`; Codex-native
variants belong in `../codex/skills/`; Pi-native variants remain in `../pi/skills/`.

Codex has no separate top-level agent directory; Codex-specific agent metadata belongs in a
skill's `agents/openai.yaml`. The review skills' `multi_agent` custom agents (`reviewer` and
`fixer`, a different mechanism: `spawn_agent` role definitions, not skill-level identity) are
declared as `[agents.<name>]` tables in `codex/config.toml` instead; see `codex/README.md`
("Skills"). Pi has no built-in custom-agent directory; use a
Pi package or extension when a custom agent needs runtime integration.

Installer projections consume these current source areas. The released historical roots
`ai-agents/shared/skills/`, `ai-agents/claude/skills/`, and `ai-agents/codex/skills/` remain
compatibility identifiers for safe upgrade ownership detection only; installers never recreate
them.

## Skills

Every portable skill under `skills/*/`, projected to Claude Code, Codex CLI, and Pi (`skills/_shared/`
is a shared-resource directory, not a skill, and is excluded below). Descriptions are each skill's
own `SKILL.md` frontmatter, trimmed to one line. Claude-native skills live in `../claude/skills/`
(see `../claude/README.md`); Codex-native and Pi-native skills would live in `../codex/skills/` and
`../pi/skills/` respectively, both currently empty.

The skills taken from [mattpocock/skills](https://github.com/mattpocock/skills) are forked from
upstream commit `6f7f783` (2026-11-25) and locally owned. Each keeps its `agents/openai.yaml` Codex
metadata, and [`LICENSES/mattpocock-skills.txt`](LICENSES/mattpocock-skills.txt) holds upstream's
MIT notice. They are changed here like any local skill and are not re-synced. When upstream
changes, read its diff and port an idea only when it passes the eval in
[`evals/factory-baseline/`](../evals/factory-baseline/). `git log -- ai-agents/skills/<name>` shows
each fork's local changes. `code-review` started from upstream's `code-review`, and `router` from
upstream's `ask-matt`.

- **`agent-staging`** — Per-workspace drop and exchange zone where the developer and their agents leave files for each other across sessions, with an `agent-inputs\` lane and an `agent-outputs\` lane.
- **`bicep-cost`** — Estimate the monthly Azure cost of a Bicep template from retail list prices, or the change between two versions, with usage assumptions asked once.
- **`codebase-design`** — Shared vocabulary for designing deep modules.
- **`code-review`** — Review the diff since a fixed point on Standards, Spec, Bugs and Scope, plus Security, Performance, Tests, Architecture, Pipelines, Docs and Comments lenses picked by what the diff touches.
- **`council`** — Cost-bounded adversarial review of a non-diff artifact.
- **`critique-spec`** *(trial)* — Lint a spec against the spec contract, then stress-test the spec and its change plan against the project's domain model before any code is written: terminology drift, wrong bounded context, ADR contradictions, bad dependency edges, reinvented concepts, workarounds a reshape would remove.
- **`cross-examine`** — Grill the user on the current diff until they can explain it to a junior engineer and defend it to the reviewer who must approve it, then offer to open the PR.
- **`diagnosing-bugs`** — Diagnosis loop for hard bugs and performance regressions.
- **`domain-modeling`** — Build and sharpen a project's domain model.
- **`fix-findings`** — Apply fixes for blocking findings from code-review.
- **`formalize-spec`** — Turn the current conversation into a verifiable spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed, in the spec template.
- **`handoff`** — Compact the current conversation into a handoff document for another agent to pick up.
- **`health`** — Manual engineering health audit of your agent setup: Claude/Codex config drift, hooks, MCP, skills, memory and skill supply-chain security, and AI-maintainability drift.
- **`i-have-adhd`** — Shape output for a reader with ADHD: lead with the next action, number multi-step work, restate state across turns, suppress tangents, give specific time estimates, make wins visible. `disable-model-invocation: true` — invoke explicitly with `/i-have-adhd`; stays on until "stop adhd mode". Adapted from [ayghri/i-have-adhd](https://github.com/ayghri/i-have-adhd) (MIT).
- **`implement`** — Build a spec's change plan, or one ticket, as its single builder: each slice in order, test-first at the agreed seams, with the gate checks per slice, then review, with the blocking findings fixed in this same session.
- **`implementer`**: Coding rules for the `implementer` agent across PowerShell 7+, C# / .NET 8+ and Azure Bicep, with per-language references. Preloaded by the agent; not invoked by the model.
- **`improve-codebase-architecture`** — Scan a codebase for deepening opportunities, present them as a visual HTML report, then grill through whichever one you pick.
- **`jj`** — Use when working in a Jujutsu (jj) repository: making/describing changes, syncing with a remote, rewriting history, managing bookmarks or workspaces, or recovering via the op log.
- **`llmwiki-insights`** — Read an LLM-maintained wiki (Karpathy's LLM Wiki pattern) and synthesize prioritized, actionable findings about the subject matter it documents.
- **`project-brain`** — Load and maintain the "project brain": durable cross-repo initiative knowledge (core context, volatile STATUS, ADRs, research, reports) that lives in a git repo outside any single code repo, so work spanning multiple repos/worktrees/spikes stays coherent between sessions. Also packaged as a Claude Code plugin for machines without these dotfiles; see [Standalone project-brain plugin](#standalone-project-brain-plugin).
- **`pr-review`** — Review someone else's pull request on GitHub or Azure DevOps, end to end.
- **`prompt-draft`** — Draft a new prompt from a task description, applying the 12-lever prompting checklist from scratch.
- **`prompt-lint`** — Score, critique, and rewrite an existing prompt against the 12-lever prompting checklist: output format, acceptance criteria, scope, and reasoning-extraction risk.
- **`prototype`** — Build a throwaway prototype to answer a design question.
- **`prove-it`** — Empirically prove a fix or feature works by diffing observed behavior between the base branch and the current branch. Sets how much proof a spec's risk tier needs, and is the acceptance verifier's method at T1 and T2.
- **`redraft`** — Scrap the current fix and redo it properly, using everything learned while building the mediocre version.
- **`refactor-agents-md`** — Refactor an AGENTS.md file to follow progressive disclosure: split it into a minimal root file plus linked category files.
- **`refine-until-ready`** — Review a change and fix what blocks it, in small in-scope fixes, until nothing blocking is left.
- **`requirements-gathering`** — Interview the user relentlessly about a plan, decision, or idea until every decision is settled and, for work to build, the spec contract is complete.
- **`research`** — Investigate a question against high-trust primary sources and capture the findings as a Markdown file in the repo.
- **`mslearn`** — Look up current Microsoft Learn documentation and code samples with the pinned `@microsoft/learn-cli`, the same service as the Learn MCP, so Claude Code, Codex and Pi use one path. Adapted from the CLI's own `microsoft-learn-cli` skill (MIT).
- **`retro`** — The correction loop: turns repeated mistakes into checks at the highest layer, one class per change.
- **`rfc`** — Draft and create an Azure DevOps "Request for Change RFC" work item in the configured work project.
- **`router`** — Ask which skill or flow fits your situation, or route a review to the right reviewer.
- **`setup-factory`** — Configure this repo for the software factory and the engineering skills: set up its issue tracker, its triage and approval labels, and its domain doc layout.
- **`setup-home-repo`** — Set up or adopt a Home Repo (`gateroom`) for a workspace on any machine, in four steps with an approval gate before any change.
- **`tdd`**: Test-driven development. `references/` holds the PowerShell, C# and Azure Bicep mechanics; the Bicep gates need the **Bicep CLI** on PATH and the **PSRule.Rules.Azure** module (`Install-Module PSRule.Rules.Azure -Scope CurrentUser`) and run offline.
- **`teach`** — Teach the user a new skill or concept, within this workspace.
- **`techdebt`** — Inventory non-architectural tech debt and hand approved findings to to-change-plan.
- **`to-change-plan`** — Break a spec, plan, or the current conversation into a change plan, an ordered stack of small slices that are each reviewable and revertible on their own, with tidying apart from behaviour.
- **`to-hld`** — Turn the current conversation and codebase understanding into a high-level design document: decisions plus logical mermaid diagrams, no interview.
- **`to-pullrequest`** — Create a pull request on GitHub (`gh pr create`) or Azure DevOps (`az repos pr create`) with a drafted title/body that has been run through the `write` skill first, so AI-sounding prose never ships in a PR description.
- **`to-questionnaire`** — Turn a decision you can't fully answer into a questionnaire for someone else to fill in.
- **`triage`** — Move issues and external PRs through a state machine of triage roles, categorise, verify, grill if needed, and write agent-ready briefs.
- **`wait-what`** — Stop.
- **`walk-me-through-it`** — Walk me through a diff like a senior mentoring a junior: pair-programming style, chunk by chunk, concise, open to questions.
- **`wayfinder`** — Plan a huge chunk of work (more than one agent session can hold) as a shared map of decision tickets on your issue tracker, and resolve them one at a time until the way to the destination is clear.
- **`wizard`** — Generate an interactive bash wizard that walks a human through steps only they can perform.
- **`worktree-janitor`** — Automate the post-merge worktree cleanup ritual for a bare-worktree repo layout: scan every worktree, check merge/completion status (GitHub or Azure DevOps) or the project-brain STATUS.md for local-only work, then remove and branch-delete what is confirmed safe.
- **`wrapup`** — Two-question self-review before ending a session, run before /clear, /compact, or quitting so the agent reflects while it still has the turn.
- **`write`** — Remove AI-sounding wording from any text another human will read (commit messages, code comments, config comments, CHANGELOG and README entries, in-repo docs, drafts, long-form articles, PR and ticket descriptions, acceptance criteria, and PR/ticket comments) while preserving the author's intent and voice.
- **`writing-for-agents`** — Writing documents for agents.

## Standalone project-brain plugin

`skills/project-brain/` is also a Claude Code plugin root. It holds `.claude-plugin/plugin.json`,
`hooks/hooks.json`, and the SessionStart loader script. The repo-root
`.claude-plugin/marketplace.json` lists it. Use this on a machine that does not run the dotfiles
setup:

```powershell
claude plugin marketplace add jinyeow/dotfiles
claude plugin install project-brain@dotfiles
```

The plugin sets no `version`, so each commit is a new version. Third-party marketplaces do not
auto-update by default. To get new commits, run `claude plugin marketplace update dotfiles`, then
`claude plugin update project-brain@dotfiles`.

The hook needs PowerShell 7 (`pwsh`) on `PATH`. The plugin does not create
`~/.claude/project-brain/brains.json`. Until a brain workspace exists, the hook loads nothing. To start
a brain, follow the `project-brain` skill's "New workspace" step. It creates the brain repo from the
skill's `templates/` and writes `brains.json`. The plugin does not include the separate
`setup-home-repo` skill, which sets up an optional Home Repo.

Do not install the plugin on a machine where `setup.ps1 -Module claude` has run. That setup
already places the skill in `~/.claude/skills/` and registers the same hook in `settings.json`,
so the plugin would load both twice. The Codex and Pi projections are unaffected by the plugin.
