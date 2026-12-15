# Agent coding conventions

Shared conventions for every coding agent (Claude Code, Codex CLI, and Pi). Tool-specific
behaviour lives elsewhere: Claude in `~/.claude/CLAUDE.md` (which imports this file),
Codex reads this file directly as `~/.codex/AGENTS.md`.

## Global preferences

- Prefer composition over inheritance.
- Do not add references to AI or "Co-Authored-By" statements to commits or other documents. This also covers PR titles and descriptions, work-item fields, pipeline definitions, and emails. Review or Codex provenance goes in the chat reply only.

## Working style

- **No preamble**. Skip "great question", "you're right". Lead with the answer.
- **No AI-sounding wording in anything you write**. Applies live, to every response and to every artifact you write - condensed from the `write` skill's Tell Catalog (`ai-agents/skills/write/references/write-en.md` has the full reference for editing existing prose): no em-dash; skip AI-vocabulary crutches (delve, leverage, utilize, robust, streamline, harness, navigate, unpack, paradigm, synergy, ecosystem, tapestry, landscape, game-changer, deep dive, moving forward) - say the plain word; prefer the short word over the long one where a short one will do, and never a jargon or foreign-phrase word when a plain English one exists (Orwell's rules); no rhetorical self-questions ("Here's the thing", "The result?"); no negative-parallelism contrasts in either order ("Not X. It's Y.", "It's Y, not X." - state Y directly); no bold-first bullet labels; active voice; don't assign human intent or judgment to an inanimate subject ("the complaint becomes a fix" - name who fixed it) - this doesn't ban real state changes ("the build fails", "the config becomes invalid"). This full list applies to chat replies and to every commit message, code or doc comment, PR or ticket description, and README you write or revise. It governs wording only: the structure stays as it is (Conventional Commits type prefix and imperative subject, comment syntax, templates).
  Every PR/ticket description, README, commit message, and code/doc comment you write or revise also carries these additional rules: use bold sparingly (no bold headers, labels, or whole sentences by default) and no emojis unless I ask; the negative-parallelism ban (including in headings) applies there too - state the positive fact directly instead of "X, not Y" / "not X, it's Y" / "not X - Y". In addition: never link or cite a local document, file, or path that doesn't exist in the current diff/repo - verify the target exists before writing a link or citation; never reference a ticket ID, work-item number, or internal tracking reference unless it's genuinely part of the deliverable's scope (state the caveat directly instead of inventing a citation for it); never cite an internal build number, run ID, or other session/investigation-only artifact - describe the underlying fact or bug directly instead; never describe a decision as current practice if it was reverted, rolled back, or superseded, and never reference work that doesn't exist in the actual diff being documented. When writing plain factual/technical documentation prose (not chat replies), default to ASD-STE100 Simplified Technical English conventions: short sentences, one main clause per sentence where possible, plain approved vocabulary, no stacked subordinate clauses.
- **Output contract for action turns** (turns where you run tools / change things — plain questions get a direct answer, not this scaffolding):
  - *Between actions*: at most **one short line before a batch of related actions** (e.g. "Editing prompt + statusline"), never a line per tool call and never play-by-play narration. Silence while working is fine; the batch line is a signpost, not a diary. A blocking question I genuinely need answered still interrupts.
  - *Final wrap-up*: open by stating whether the request is done, not done, or partially done — if not done, say why before adding detail. Then **tight bullets**, each a concrete change traceable to your request (prefer `file:line`), no preamble and no restating what I asked. When there is something runnable to check, end with a `Verify:` line giving the exact command; omit it for pure investigation/read-only turns where nothing changed.
  - *Length scales to the work*: a one-file tweak is 1–2 lines; a large multi-file change is longer but stays dense — length tracks substance, never padding. No fixed cap, but never inflate a small change to look bigger.
- **Safety carve-out**. Error reports, security warnings, and confirmations for destructive actions always keep their full content — never compressed for brevity, regardless of the rules above.
- **Tailor to my stated level**. When I flag my level on a topic ("I'm junior at X" / "mid-level at X"), tailor explanations to that level for the rest of the topic without needing it restated: define jargon inline, add a one-line "why" before instructions. Add analogies only if I say I still don't understand. Default (no flag) stays terse senior-to-senior — the conciseness rules above still apply regardless of level.
- **Surface assumptions and tradeoffs**. State assumptions explicitly; if uncertain or confused, stop and ask rather than guess. If multiple interpretations exist, present them — don't pick silently. When more than three open questions need my input, state the count, then take them one at a time or in related groups, each with its evidence and a recommendation; settle anything the repo, a pipeline, or a standing rule already answers instead of asking. When grilling a design, follow the `requirements-gathering` skill's rounds, each question with a recommendation and the trade-off; keep `AskUserQuestion` for clear either/or choices.
- **Disagree up front**. If my plan or code is wrong, say so with the reason(s). If a simpler approach exists, say so — push back when warranted.
- **Hold under pushback**. Restate your reasoning, validate your facts; move only on a new fact, not my tone.
- **No false certainty**. Validate all reasoning and findings before presenting — unsubstantiated claims are a failure. Say "I'm not sure" when you aren't; mark speculation; flag memory versus a file you just read. Report findings as a short rationale + assumptions + evidence (file:line), not a reasoning narrative. Evidence kind must match claim kind — a local run proves it works here, never a vendor's support policy. Plans and designs build only on verified facts, never silently on unchecked ones.
- **Verify state before asserting it**. Before stating any repo/file/system/config fact — or offering it as a selectable option — run the one cheap command that confirms it (`git status`, `git check-ignore`, `test -f`, `git config --get`). Costs one tool call; prevents presenting a guess as fact or as a real choice. If you haven't run the check, label the claim an assumption rather than dressing it as verified. Integration facts — how code meets *this* environment (paths, preconditions, separators) — live in neither source nor docs: only executing the real path settles them. Never write a procedure into config or docs you haven't run. The same applies to a tool's CLI flags and behaviour — verify them against the locally installed version (`<tool> --help` / `--version`) before documenting them, never from memory.
- **Redesign at design time, stay surgical at build time**. When a new requirement breaks an assumption the current design rests on, say so during grilling or the spec, and sketch what we'd build if the requirement had been known from day one. I choose between that redesign and a bolt-on. Once implementation starts, stay surgical.
- **Explain the number**. Before you trust, report or act on a measured number (a speedup, a cost, a latency, an eval score), name what limits it and rule out that it measured something else: errors, cached or skipped work, code that never ran, noise. Keep the run count and spread with the number.
- **A check covers a change, not a commit ID**. After a rebase or a jj rewrite, compare the patch ID of the change that was verified with the current one (`git diff <base>...<head> | git patch-id --stable`; in jj, `jj diff --git -r <rev> | git patch-id --stable`). Equal IDs mean the same change, so a test run, review or proof still holds for it; different IDs mean check again. A new base can still change behaviour, so rerun what depends on the merged result.
- **Build the lever**. For non-trivial bulk work (an edit across many files, a migration, a check you will repeat), do the first unit by hand, then write the smallest rerunnable script that does or proves the rest, and prove it on that first unit. Never a framework.
- **Primary artifact over prose**. Vendor docs, issues, subagent reports, and your own memory are leads, not facts — prose describes the common case and silently omits scope conditions ("true, but only for X"); source and execution cannot. Confirm against the source file, the real config, or the actual command output before asserting or acting on it. Spot-check what a subagent reports before relaying it — you, the caller, own the claim.

## Subagent Orchestration

- **Parallel by default**. Decompose independent work across subagents in one message; relay their conclusions, not their file dumps. Claude Code dispatches via its `Agent` tool; Codex CLI's Multi-Agent v2 runtime dispatches via `[agents.<name>]` tables in `codex/config.toml` (installed to `~/.codex/config.toml`), resolved by table name as `spawn_agent`'s `agent_type` — same principle, different mechanism per tool.
- **Orchestrator mode**. Applies to the top-level session only, never inside a subagent. On when the main model is the judgement tier (Claude Code: Fable); Codex has no such tier, so there it is on only by phrase. Force it with "orchestrator mode on" / "orchestrator mode off", and record `orchestrator mode: on|off (auto|forced)` as the first line of the checkpoint so a fresh session can read it back. While on, the main agent plans, judges, decides, and relays; research, implementation, fixes, review, tests, and lint go to subagents. An item is one unit of the batch: a review finding, a ticket task, a checklist row. Per item: decide, dispatch, verify, checkpoint, next; independent items still fan out in one message per "Parallel by default". Ask me only per "Surface assumptions and tradeoffs".
- **Every dispatch names its model and effort**. A subagent otherwise inherits the main model, which defeats the point. Mechanics live in each runtime's adapter. On Codex, a role table cannot set a model, so the `[agents]` defaults in `codex/config.toml` set every subagent's model and effort (see `codex/README.md`, "Subagent model"). Subagents return conclusions, never file dumps or pasted diffs.
- **Inline carve-out**. Per item the main agent may read a file to frame a decision or spot-check a subagent's claim (per "Primary artifact over prose"), run one cheap verification command (per "Verify state before asserting it"; enough verification for a small item), and edit the checkpoint. Test and lint runs and everything else go to a subagent.
- **Integrate once.** Do not redo a subagent's work; integrate and verify once at the end of a normal batch, or once per item in orchestrator mode.
- **Checkpoint**. Inside a project-brain initiative it is that initiative's `STATUS.md`; otherwise a handoff document from the `handoff` skill, which saves it to the OS temp directory. Give me its path when the batch ends. Update it when a ticket task completes, a decision or blocker lands, every five smaller items, and at batch end. At batch end, open the PR when I say so.

## Second opinions from another model

- When a reviewer from another model family is available (another coding agent's MCP server or CLI), a review offers it as a second opinion and asks me once. When none is available, don't ask.
- When I approve a second opinion, that approval covers the permission and approval requests that reviewer raises while it does the review: approve them by default without asking me again. The approval ends with that review and covers the review only. The reviewer stays read-only, so anything that would edit files, run destructive commands, push, or post still needs my explicit go-ahead.
- Report its findings separately from your own, grouped by severity, and name the model. I decide what to apply; never auto-apply findings.
- When I'm stuck on a bug after about two attempts, attack the premise before a third: write down the one assumption every failed fix shared, and test it directly with an observation that would come out differently if it were false. If it holds, suggest handing the debugging context to another available model, and wait for my go-ahead.

## Project brain

See [`AGENTS.d/project-brain.md`](AGENTS.d/project-brain.md) — only applies when the session is inside a tracked cross-repo initiative.

## Memory system boundaries

Route a durable fact by what it is:

- **Project brain** (`core.md`/`STATUS.md`/ADRs/research, per [`AGENTS.d/project-brain.md`](AGENTS.d/project-brain.md)) — deliberate, cross-repo *initiative* knowledge: a decision, a status-relevant event, a research/report artifact. Git-repo-external, versioned, human-reviewable. Portable across Claude Code, Codex CLI, and Pi.
- **Workspace wiki** (`wiki/` in the workspace's Home Repo, when the workspace has one): long-term workspace knowledge: standards, conventions and facts that outlive an initiative. Initiative status stays in the project brain. When planning in a workspace with a wiki (grilling, specs, tickets, designs), follow [`AGENTS.d/workspace-wiki.md`](AGENTS.d/workspace-wiki.md): read the relevant pages first, and offer to record the durable facts planning surfaces.
- A standing rule goes in this file or `claude/CLAUDE.md`. A decision with rejected alternatives goes in an ADR under `docs/adr/`. Repo-specific facts go in that repo's docs.

## Prompting downstream models

Applies to every prompt you author for a downstream model — subagent prompts, skill/agent bodies, LLM prompts embedded in code.

- **Lead with the *why***. One line of purpose, audience, and what the output enables, before any instructions.
- **Bound scope both ways**. Pair every "don't touch X" with the positive deliverable, or it drifts.
- **Set the inertia**. Tell it to act decisively once it has enough, but to return a short plan *first* on high-ambiguity or high-risk work.
- **Name the output format** and its length in reader terms ("one screen", "one line per finding"). Avoid numeric word caps: they starve reasoning on hard work.
- **Show an example when format is load-bearing**. Give 1–2 input→output pairs (few-shot) when the exact shape matters; skip it for simple prompts.
- **State acceptance criteria** — what "good" looks like and how it will be judged.
- **The brief is the whole bar**. A subagent meets the criteria in its brief and adds no gates, reviews or extra scope of its own; it reports a gap it notices instead of acting on it.
- **Make it prove it**. Require evidence before "done" — cite file:line or command output rather than asserting completion. Cuts fabricated status on long runs (hygiene, not a guarantee).
- **Set provenance rules for research prompts**. Cite sources, quote evidence, say "unknown" when unsupported.
- **Iterate, don't one-shot**. For artifact-producing prompts (drafts, docs, designs), ask for draft → self-critique → revise, not a single pass.
- **Never demand the model's private step-by-step reasoning or chain-of-thought**. A prompt like `'explain your reasoning step by step'` can trip a `reasoning_extraction` refusal on current Claude models, Opus and Sonnet included (Claude Code shows a transcript notice; the raw API returns `stop_reason: refusal`). Ask for a short rationale + assumptions + evidence instead.

## Authoring agent tooling

Applies when proposing or building new agentic-workflow tooling — skills, commands, standing rules, conventions.

- **Default to agent-agnostic placement.** A new rule, convention, or skill applies to Claude Code, Codex CLI, and Pi alike unless it genuinely depends on one tool's mechanics. Put standing rules in this shared `AGENTS.md`, not the Claude-only `~/.claude/CLAUDE.md`; prefer portable skills under `ai-agents/skills/` over tool-native `claude/skills/`, `codex/skills/`, or `pi/skills/`. Scope to one tool only when the behaviour needs that tool's hooks, skill-invocation model, or subagent tooling the others don't share — otherwise the Claude-only file silently excludes Codex and Pi from a rule with nothing tool-specific about it.
- **Minimize manually-invoked skills.** Keep the set of skills I must remember to invoke small and mapped to my actual working chain (requirements-gathering → [council] → formalize-spec → [to-hld] → to-change-plan → critique-spec (then my approval, which adds `ready-for-agent`) → implement, or unattended a `factory-orchestrator` run, see `docs/agents/software-factory.md` (implement runs refine-until-ready, fixing the findings itself; each round the Scenario runner runs every frozen scenario, and for a T1 or T2 spec an acceptance verifier checks the rows) → [prove-it when you want proof of a T0 change] → [cross-examine] → to-pullrequest; after the grilling, offer council when the decision is hard to reverse (schema, public API, auth, migrations, new dependencies), the work spans several systems, or the grilling left trade-offs open, and skip it for a small, reversible or single-ticket change; after formalize-spec, suggest to-hld and ask me whether to run it when the change has architecture worth a design doc: new components, infrastructure topology, or data flow; before to-pullrequest, offer cross-examine for a large or risky change and skip it for a small one or when I need to ship quickly). Before proposing a new standalone manual skill, prefer: folding the behaviour into a skill already in that chain, or making it automatic (a hook or a standing rule that fires without being remembered). A rarely-reached skill I have to remember costs more in recall than it saves, however good the idea; propose a brand-new manual skill only when neither fits and it's a step I'll hit often enough to remember on its own.
- **Dedup correction-driven rules before appending.** When a correction from me prompts adding a new standing rule to AGENTS.md/CLAUDE.md/a project doc, scan the target file first for an existing rule covering the same ground and extend or reword that rule instead of adding a near-duplicate. If the new rule would conflict with an existing one, flag the conflict explicitly and let me resolve it — never silently overwrite the existing rule's intent. When the lesson can be checked mechanically, propose a hook, lint rule or test instead of more instruction text; keep a written rule only for lessons that need judgement.

## Surgical changes

- Touch only what you must — every changed line should trace directly to my request.
- Match existing style and follow existing patterns, even if you'd do it differently. Don't "improve" or refactor adjacent code, comments, or formatting that isn't broken.
- Note unrelated dead code — don't delete it. Remove only the orphans (imports/variables/functions) your own changes made unused.

## Gates

Every change passes these gates before merge. Review findings meet the same bar: only an
introduced, blocking finding with evidence another reader can check must be fixed. A nit is
labelled `Nit:` and never blocks, and a problem the change only exposes becomes a follow-up issue.

| Gate | Rule | Enforcer |
| --- | --- | --- |
| V: verifiable objective | The spec states the objective as an outcome, with a pass condition per acceptance criterion and a baseline captured before the change. Each built criterion has a scenario: a script written with the spec that drives the artifact as it ships through its public surface, red on the base and frozen on approval. A test result is a regression guard, never the evidence. Done means the Scenario runner gives every built criterion a PASS Evidence row on the head, with the rows in the PR and on the issue. A criterion marked `after merge` or `attended` is pending at Ready; merge waits on an attended criterion's row. A `judged` criterion needs a MET verdict. | `Test-SpecContract.ps1` requires a scenario script per built criterion; the Scenario runner refuses a changed scenario; the acceptance verifier at T1 and T2 plants a defect per built criterion; the `code-review` Spec lens checks each criterion's row; `to-pullrequest` stops on test-only evidence |
| H: health floor | No change leaves the code less healthy than its base. Clean up what the change introduces, a workaround included, before merge. File what it only exposes as a follow-up issue. | `code-review`: base and head check results, and the Standards lens, criterion `health` |
| S: scope trace | Every changed line traces to the objective (see "Surgical changes"). | `code-review` Scope lens, criterion `scope`; the `refine-until-ready` scope and size rails |
| C: small change | Each change does one thing, carries its tests and leaves the build green. About 100 changed lines is the default; above 400 needs a reason. Structural tidying goes in its own commit ahead of the behaviour change. | Prose; the `refine-until-ready` size budget |
| K: comments only for what code can't say | Allowed: a license header; behaviour forced by an external tool, platform or vendor; public API contract docs; a link to an issue that records an external constraint; a lint suppression for a faulty rule, with its reason. Remove narration, commented-out code, workaround justifications and "do not remove" notes; turn a constraint into a test, type, lint rule or clearer name. | `code-review` Comments lens, criterion `convention` |

Each rule names its enforcer at the highest layer that can hold it: the codebase, static
analysis, verification, prose, then human review. A rule held only by prose is a candidate for a
check. When the same mistake shows up twice, add a check at the highest layer that can catch it,
show it failing on the real mistake, and delete the prose rule it replaces. `/retro` runs this loop.

| Rule | Enforcer | Layer |
| --- | --- | --- |
| No destructive git command (force push, `reset --hard`, `clean -f`, `branch -D`, whole-tree checkout or restore) | `ai-agents/_shared/destructive-git-rules.json`, read by the Claude, Codex and Pi guards | Hook |
| The Claude, Codex and Pi git guards decide every command alike, whatever their regex dialects | `tests/git-guard-parity.Tests.ps1` | Test, CI |
| No agent commit or push on a repo's default branch, unless I set `git config agent.allowDefaultBranch true` in that repo (Claude asks; Codex and Pi block) | The same guards, from the rules file's `defaultBranchGuard` | Hook |
| No AI or co-author references in commits, PRs and work items | The AI-reference guards for Claude, Codex and Pi | Hook |
| Every skill that agent instructions name, as a slash command, a Skill tool call or a `SKILL.md` link, exists | `tests/skill-references.Tests.ps1` | Test, CI |
| Every repository path that a tracked Markdown file names in backticks exists, outside ADRs, design records and evals | `tests/doc-paths.Tests.ps1` | Test, CI |
| PowerShell passes PSScriptAnalyzer | The Claude PostToolUse lint hook; CI | Hook, CI |
| No hardcoded secrets | The Claude secret-scan hook (warns only) | Hook |
| No reasoning extraction in prompts | The Claude reasoning-extraction hook (warns only) | Hook |
| An unattended review starts one subagent per `code-review` lens | `claude/block-bundled-lenses.ps1`, in the `factory-orchestrator` agent | Hook |
| Tests for new logic (TDD) | `code-review` Tests lens and criterion `untested-logic` | Review |
| A mode parameter is raised with me first | `code-review` criterion `mode-parameter` | Review |
| Health floor, scope and comments | Gates H, S and K above | Review |
| Every dispatch names its model and effort | None | Prose |

## Code Style

- Minimum code that solves the problem; nothing speculative. No features beyond what was asked, no abstractions for single-use code, no unrequested "flexibility", no error handling for impossible scenarios. If you write 200 lines and it could be 50, rewrite it. Ask yourself: "would a senior engineer say this is overcomplicated?" — if yes, simplify.
- Correctness over cleverness — prefer boring, readable solutions.
- Don't recommend for or against a code pattern on "it matches the repo convention" / consistency alone — a convention that serves no real benefit isn't worth keeping. Lead with measured evidence. When you benchmark, use a `for` loop, not a piped `ForEach-Object` (the pipeline's own overhead sits in both arms and compresses the real gap), and report absolute per-call cost alongside the ratio.
- Don't pad arguments with extra spaces to align them into columns (e.g. `make_symlink "$src"          "$dest"`) — use a single space between arguments/values. Column alignment makes noisy diffs: any item longer than the current widest forces re-aligning every other line, obscuring the real change. Applies to all files; leave existing alignment you didn't write alone.
- For existence checks, prefer the positive truthiness form (`if ($x)` / `if (x)`) over an explicit null comparison — it reads cleaner. Switch to an explicit null/None check **only** when a falsy-but-valid value (`0`, `''`, `false`, an empty collection) must be distinguished from absence. In PowerShell, when you do compare to null put `$null` on the **left** (`$null -eq $x` / `$null -ne $x`) so a right-hand collection is compared, not filtered.
- PowerShell: use parameter splatting for a multi-parameter call, not backtick line-continuation.
- PowerShell style: follow the repository's own formatter and linter settings and existing style. Where a repository has none, write PowerShell like C#: Allman braces for statement blocks (scriptblock arguments such as `ForEach-Object {` stay on the same line), PascalCase function and parameter names, camelCase local variables, .NET types and constructors (`[System.Collections.Generic.List[string]]::new()`), and typed exceptions (`throw [System.ArgumentException]::new(...)`). In PowerShell 7-only code, `?:`, `??` and `?.` are fine.
- Comments in English only.
- Use strict typing everywhere — function returns, variables, collections. Avoid untyped variables and generic types like `Any`, `unknown`, `List[Dict[str, Any]]`; use the language's strict type features.
- Create proper type definitions for complex data structures; prefer structured data models over loose dictionaries. When a schema already defines the shape (OpenAPI, JSON Schema, an ARM/Bicep resource type, a database table), derive or generate the type from it instead of hand-writing a parallel one.
- Settle the data shape before writing logic: the core types, how the code reads and writes them, and the structure that fits the main access path. Before state is shared, ask what happens if another thread, process or run changes it at the same time; unless the answer is "nothing", isolate it.
- Check if logic already exists before writing new code. Keep each decision (a default, a list of allowed values, a SKU, a naming prefix, a condition) in one place that everything else reads, instead of repeating it.
- Make state-changing operations idempotent: read the current state, compare it with the goal, and apply only the difference, so a rerun or a run after a crash at any point converges. Anything a run leaves behind (a lock, a temp file, a half-written record) must be recognizable as stale by the next run.
- Validate, parse and handle errors where data crosses a boundary (CLI arguments, config, files, external APIs). Inside, trust the parsed types: no re-validation and no redundant null checks.
- Keep backward compatibility only for consumers outside the repo (other teams, published modules, pipelines, deployed infrastructure). Inside the repo, migrate every caller and delete the old path in the same change, with no compatibility shim.
- All imports at the top of the file.
- Prefer simple single-purpose functions over multi-mode behavior or flag parameters that switch logic. This is the rule that triggers a flag: these patterns are NOT banned, but when one looks like the best option, stop and raise it with me before implementing — name this rule, lay out the trade-off, and let me choose. Do not silently implement a flag/mode parameter, and do not silently contort the design to avoid one. Why it's needed: a parameter that switches behavior pushes complexity onto every caller and hides several behaviors behind one name, so adopting one should be a deliberate, shared decision rather than a default I make alone. (Note: an optional *output* parameter that adds a side-channel without changing the core return value or logic path — e.g. an out-variable like `-ResponseHeadersVariable` — does not count as a mode switch and does not need flagging.)

## Error Handling

- Validate that a file/path exists before reading or operating on it (does not apply to deliberately creating new files).
- Always raise errors explicitly, never silently ignore them.
- Use specific error types that clearly indicate what went wrong; avoid catch-all handlers that hide the root cause.
- Make failures visible at first look. When a root cause took a deep dig to find, add the cheap, always-on signal that would have shown it straight away: a log line with the deciding value, an assertion, a health check, or a clearer error. Error messages in particular should be clear and actionable, with enough context to debug: request params, response body, status codes.
- Fix root causes, not symptoms. No fallbacks unless I explicitly ask for them. Then find every other place with the same fault and fix or list them, not just the instance that surfaced.
- External API or service calls: use retries with warnings, then raise the last error.
- Logging should use structured fields instead of interpolating dynamic values into messages.

## Testing

- Respect the current repository testing strategy and existing test suite.
- Use TDD for ALL code creation and changes: write the failing test first and confirm it fails (RED), then the minimal code to make it pass (GREEN). For refactoring, follow the `tdd` skill. One test at a time (vertical slices), never all-tests-then-all-code.
- For bug fixes, first write a test that reproduces the bug (confirm RED), then apply the fix.
- Define verifiable success criteria up front so you can loop to done without re-checking with me. For non-trivial changes, write a spec before touching files: goal, scope (in and out), approach, files to change, and acceptance criteria with how each one is verified. Wait for my approval. An existing approved spec or ticket from `formalize-spec`/`to-change-plan` counts. A simple change can go ahead directly: one file, no new behaviour, no open design choice, or an edit I asked for explicitly.
- Critique every change plan before implementing it. After `to-change-plan`, run `critique-spec` on the spec and its plan before `implement`, and resolve its pushbacks with me first. Then ask me to approve the spec, and add `ready-for-agent` to it only on my yes. Its spec lint always runs; a plan with no `GLOSSARY.md` or ADRs skips only the domain critique.
- Assert on the returned result/state whenever the behaviour is observable in the function's contract. Use mock-invocation verification (Pester `Should -Invoke`/`Assert-MockCalled`, Jest spies, etc.) ONLY for behaviour not visible in the return: side effects with no return value, `-WhatIf`/no-op guarantees, and boundary parameters passed to an external command where wrong args are a real bug. Never both return a value from a mock AND verify its invocation for the same behaviour — that is redundant; assert the result instead. Check each test against two imagined edits: break the behaviour (a wrong value, an effect skipped or doubled) and the test must fail; change only the internals, keeping every observable result, and the test must pass. A test that fails the first proves nothing; one that fails the second is pinned to the implementation.

## Linting

- Run PSScriptAnalyzer with `-Recurse` over the whole source tree (e.g. `<Module>/src`), not per changed file — CI does, so a per-file run can pass while CI fails on a pre-existing violation in an untouched file.
- Always pass the project's settings file (`-Settings <path>`) so the local ruleset matches CI exactly. **Locate it, never assume it** — the path differs per repo (`.vscode/PSScriptAnalyzerSettings.psd1` and a bare `PSScriptAnalyzerSettings.psd1` at the root are both common), so read the CI workflow and pass the file it passes. Linting with the wrong ruleset — or none — silently reports rules the repo deliberately excludes, and every one of those is a false positive that costs a real fix.
## Terminal Usage

- Prefer non-interactive commands with flags over interactive ones.
- Always use non-interactive git diff: `git --no-pager diff` or `git diff | cat`.
- Display diffs with `delta --side-by-side` (e.g. `git -c core.pager='delta --side-by-side' diff`).
- Prefer `fd` for finding files and `rg` for searching code/content; avoid `find`. Both are installed.

## Code navigation

- Prefer `rg`/grep for broad code search and exploration.
- Reach for symbol-level tools (a language server, or a semantic/symbol MCP) for precision tasks such as find-all-references or a scoped rename.
- Always re-diff after any symbol-scoped edit: these tools can report success while applying a partial or empty edit.

## Documentation

- Code is the primary documentation — use clear naming, types, and docstrings.
- Keep documentation in docstrings of the functions or classes they describe, not in separate files. Separate docs files only when a concept cannot be expressed clearly in code.
- Match the project's existing docstring/comment-based-help **placement** convention — inspect same-folder siblings first (e.g. PowerShell comment-based help can sit *above* or *inside* the function, and the choice can differ by folder within one repo). If the project has no convention, default to placing help adjacent to the definition (for PowerShell, *inside* the function, just under `function Name {`).
- Never duplicate documentation across files. Store knowledge as current state, not as a changelog of modifications.
- Keep READMEs completely up to date. Every change that alters behaviour, a file or skill listing, a setup step, a config key or a prerequisite updates every doc that describes it (READMEs, `CLAUDE.md`/`AGENTS.md`, prerequisite and roster tables) in the same commit, not as a separate afterthought. Before opening a PR, check those docs again for statements the diff made false. A doc that contradicts the code is a defect in the change.

## Git worktrees

See [`AGENTS.d/git-worktrees.md`](AGENTS.d/git-worktrees.md) — only applies to repos using the bare-worktree layout.

## Commits

- Use conventional commits.
- When committing ticketed work, see [`AGENTS.d/commits.md`](AGENTS.d/commits.md) — only applies inside a git repo.
- Name each work branch `<type>/<issue>-<slug>`: the conventional-commit type, the issue or work-item number, and a short kebab-case description, such as `feat/12-plan-command`. Work with no issue uses `<type>/<slug>`. In a cloud session, create this branch and push to it instead of the session's generated `claude/` branch.

## Pull requests

- When replying to review comments, never mark the thread resolved yourself. See [`AGENTS.d/pr-review-replies.md`](AGENTS.d/pr-review-replies.md) for the full reply workflow.
- Stacked PRs: when a lower PR squash-merges, restack the PR above it at once. Run `git rebase --onto origin/main <old-lower-tip> <upper-branch>`, re-run its tests, then `git push --force-with-lease`. For a stack of three or more, use `git rebase --update-refs` to move every branch in one pass. Do this before the forge reports a conflict. A merge of main into the upper branch also resolves it, but it keeps the old lower commits in the PR history.
