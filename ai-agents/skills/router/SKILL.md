---
name: router
description: Ask which skill or flow fits your situation, or route a review to the right reviewer. A router over every skill in this repo.
disable-model-invocation: true
---

# Router

You don't remember every skill, so ask.

Invoked bare (`/router`), orient: read the flows below and point at the right entry skill. Invoked with a situation (`/router something in the pipeline keeps failing`), name the single best-fit skill, say in one line why it beats its neighbours, and give the exact command to run next. The router only recommends; the user runs the skill. The one exception is a review request, which the router routes and runs (see Reviewing and verifying).

Before stating what a skill does or recommending a step be skipped, read that skill's SKILL.md: the summaries here are for orientation only.

Skills marked (Claude Code built-in) ship with Claude Code, not this repo. On Codex CLI and Pi, use the runtime's own equivalent or skip that step.

A **flow** is a path through the skills. Most paths run along one **main flow**, and two **on-ramps** merge onto it. Everything else is standalone, or a vocabulary layer that runs underneath.

## The main flow: idea → ship

The route most work travels. You have an idea and want it built.

1. `/grill-with-docs` sharpens the idea by interview. Start here whenever you are **working in a working directory**: it's stateful, retaining what it learns in `GLOSSARY.md` and ADRs. (No working directory? Use `/grill-me` instead, covered under Standalone. Both run the same `/grilling` primitive; `grill-with-docs` leaves a paper trail, which makes it the better of the two whenever a repo is there to leave it in.)
   - Optional, before the spec: `/council`. Offer it when the decision is hard to reverse (schema, public API, auth, migrations, new dependencies), the work spans several systems, or the grilling left trade-offs open. Skip it for a small, reversible or single-ticket change. Give it the grilling summary and ask what the grilling could not catch: hidden assumptions and ways the plan fails.
2. **Branch: can you settle every question in conversation?** If a question needs a runnable answer (state, business logic, a UI you have to see), detour through a prototype, bridged by `/handoff` in both directions (a prototype lives in its own directory, which is exactly what `/handoff` is for; see Phase boundaries):
   - `/handoff` out, then open a fresh session against that file,
   - `/prototype` to answer the question with throwaway code,
   - `/handoff` back what you learned, and reference it from the original idea thread.
3. **Branch: is this a multi-session build?**
   - **Yes** → `/formalize-spec` (turn the thread into a spec). When the change has architecture worth writing down (new components, infrastructure topology, data flow), suggest `/to-hld` for a high-level design doc in `docs/design/`, and ask first. Then `/to-tickets` splits the spec into tracer-bullet tickets, each declaring its **blocking edges**. Always run `/critique-plan` on the spec and tickets next: one fresh-context critic checks them against `GLOSSARY.md` and the ADRs, and stays silent when the plan is clean. Then work the tickets one of two ways:
     - `/implement` per ticket, **clearing context between each one**. On a local tracker that's one file per ticket under `.scratch/<feature>/issues/`, worked blockers-first by hand; on a real tracker the edges become native blocking links, so any ticket whose blockers are done can be grabbed. Each ticket is self-contained, so the last one's context is disposable.
     - `/implement-spec` for the whole spec in one run. It reads the tickets as a **task graph**, runs implementer subagents across the ready **frontier** in parallel, and lands everything on one **integration branch**. Reach for it when you'd rather orchestrate the build than drive each ticket yourself.
   - **No** → `/implement` right here, in the same context window.

   Either way, the code gets built by driving `/tdd` (one red-green slice at a time) and closes out with `/code-review`. `/implement` runs both per ticket; `/implement-spec`'s implementers each drive `/tdd`, and it runs one `/code-review` over the integration branch. Reach for `/tdd` on its own when you just want to build a concrete behaviour test-first without a full spec.

4. After implementing, `/prove-it` checks the change does what it was built for: it runs the same case on the base branch and on yours and compares what happens. Then `/refine-until-ready` reviews and fixes until nothing blocking is left, re-running `/prove-it`'s case after each round, and `/prove-it` runs once more before the PR. Not happy with how a fix came out? `/redraft` scraps it and redoes it properly.
5. `/walk-me-through-it` tours the diff like a senior pairing with a junior, framed against the driving spec or ticket, and remembers what you know through a learner profile.
6. For a large or risky change, `/cross-examine` has you explain each piece of the diff to a junior and defend it to the reviewer who must approve it, and holds the PR until you pass. Skip it for small changes or when you need to ship quickly. `/to-pullrequest` then opens the PR on GitHub or Azure DevOps with a body run through `/write`, using `/prove-it`'s before-and-after runs as the evidence. It's model-invoked, so the agent reaches for it whenever it opens a PR.
7. `/retro` closes the loop. After a build, and especially one that went sideways, it looks back over the session and suggests changes to the agent's **environment**: navigation pointers, automated checks, the coding standards `/code-review` enforces, steering files, tooling. Mechanical mistakes become deterministic checks; judgement calls become coding standards. The next build then starts from a better environment.
8. `/wrapup` runs a two-question self-review before you clear or quit.

### Context hygiene

Keep steps 1–3 in **one unbroken context window** (don't compact or clear until after `/to-tickets`) so the grilling, spec, and tickets all build on the same thinking. Each `/implement` then starts fresh, working from the ticket. Run `/retro` in the session it's looking back on, before you clear; after clearing, point it at that session's log instead.

The limit on this is the **[smart zone](https://www.aihero.dev/ai-coding-dictionary/smart-zone)**: the part of the window within which the model still reasons sharply. If a session approaches it before `/to-tickets`, don't push on degraded; compact at the nearest phase boundary and carry on (see Phase boundaries).

## On-ramps

A starting situation that generates work, then merges onto the main flow.

- **Bugs and requests piling up** → `/triage`. It moves issues through triage roles and produces agent-ready issues, which `/implement` later picks up. Triage is only for issues **you didn't create**: bug reports, incoming feature requests, anything that arrives raw. Tickets that `/to-tickets` produced are already agent-ready, so **don't triage them**.

- **Something's broken** → `/diagnosing-bugs`. For the hard ones: the bug that resists a first glance, the intermittent flake, the regression that crept in between two known-good states. It refuses to theorise until it has a **tight feedback loop** (one command that already goes red on *this* bug), then fixes with a regression test. Once the fix is in, run `/retro` in the same session to ask what would have prevented the bug; where the real finding is that there's no good seam to lock it down, that's a job for `/improve-codebase-architecture`.

- **A huge, foggy effort, too big for one session** → `/wayfinder`, the most cognitively demanding flow here. When the way from here to the destination isn't visible yet, it charts a **shared map** of **decision tickets** on the issue tracker and resolves them one at a time, producing **decisions, not deliverables**, until the way is clear. Where `/grill-with-docs` sharpens an idea you can hold in one session, wayfinder is for the idea you can't, and it's slower and denser, so save it for exactly that, never a well-scoped feature.

  When the map clears, **it hands off, it doesn't build**: merge onto the main flow at `/formalize-spec`, which collapses the map's linked decisions into a buildable plan, then `/to-tickets` and `/implement` as usual. Go straight to `/implement` only when the effort turned out genuinely small.

## Reviewing and verifying

When the user asks for a review without naming a review skill, route it to one skill, pass the user's arguments through unchanged, say in one line which skill you are running and why, then run it. Do not review anything yourself. Work out the target from the arguments first and the conversation second:

| Target | Skill |
|---|---|
| A diff, branch, commit or commit range, a fixed point such as `main`, or the user's own pull request | `/code-review` |
| Someone else's pull request on GitHub or Azure DevOps: a PR link, a PR id, or "my pending reviews" | `/pr-review` |
| A spec with its tickets, when the question is whether they fit the domain model | `/critique-plan` |
| Any other document or idea: a plan, roadmap, spec on its own, ADR, design, proposal or presentation | `/council` |

If the target fits more than one row, or none, ask one question: "Is this a code review or a review of a document?" Then route.

To pick a reviewer yourself, go by what you're reviewing and how hard. Each rung escalates.

- `/code-review`: the diff on Standards, Spec, Bugs and Scope, plus Security, Performance, Tests, Architecture, Pipelines, Docs and Comments lenses when the diff touches their area. It validates every finding, rates it likelihood × impact, and ends with a merge verdict. It offers a second opinion from another model when one is available. On Claude Code it replaces the built-in `/code-review`.
- `/refine-until-ready`: the loop. `/code-review`, then `/fix-findings` (minimal fixes, one commit per fix-unit), until nothing blocking is left or a rail stops it. Reach here for "review and fix until clean"; reach for `/code-review` alone when you only want the findings.
- `/council`: a cost-bounded adversarial panel for **non-diff artifacts**. Quick mode is the default; `--debate` opts into rebuttals and `--codex` opts into an external seat. It picks the panel itself; `/council code|business|plan|doc <target>` pins it.
- `/security-review` (Claude Code built-in): a security-focused pass over the pending changes.
- `/verify` (Claude Code built-in): build and run the app and look at the result.
- `/prove-it`: drive the change on the base branch and on yours and diff the observed behaviour, not just the tests.
- `/pr-review`: **someone else's PR** on GitHub or Azure DevOps, end to end. It resolves the PR (or lists the PRs waiting on you), checks it out in the review worktree, runs the Bicep gates and `/code-review` in others' PR mode, and posts threads or a vote only on your go-ahead.

To have a diff **explained to you** rather than judged, use `/walk-me-through-it`: it emits no findings.

## Codebase health

Not feature work, just upkeep.

- `/improve-codebase-architecture` runs whenever you have a spare moment to keep the codebase good for agents to operate in. It surfaces **deepening opportunities**; picking one _generates an idea_ you can take into the main flow at `/grill-with-docs`. It's the survey that finds the candidates; `/codebase-design` (below) is the bench you design the chosen one on.
- `/techdebt` inventories non-architectural debt (dependency health, dead code, stale TODOs, test debt, suppressed checks, toolchain and doc drift) from existing tool output and hands approved findings to `/to-tickets`.

## Vocabulary underneath

Two model-invoked references that run *beneath* the other skills, each the single source of truth for its vocabulary. Reach for them directly when the **words**, not the process, are the problem; or let the skills above pull them in.

- `/domain-modeling`: sharpen the project's *domain* language: challenge a fuzzy term, resolve an overloaded word ("account" doing three jobs), record a hard-to-reverse decision as an ADR. It's the active discipline `/grill-with-docs` drives to keep `GLOSSARY.md` a clean glossary.
- `/codebase-design` is the deep-module vocabulary (module, interface, depth, seam, adapter, leverage, locality) for designing a module's *shape*: a lot of behaviour behind a small interface at a clean seam. `/tdd` and `/improve-codebase-architecture` both speak it.

## Phase boundaries

A **phase** is a chunk of work inside a session: the grilling, the implementation, the QA. At the **boundary** between two of them you have five options, and picking between them is the fuzziest decision in this whole map:

- **Continue**: stay put. Costs nothing, loses nothing.
- **Clear** (`/clear` on Claude Code): empty the window, when nothing here matters to what's next.
- `/handoff` writes a portable markdown file. Narrow: only for a **new harness**, a **new directory**, a **colleague**, or forking a side task **mid-phase**. What it buys is portability.
- **Subagent**: send a tightly-scoped task to its own window and get a report back.
- **Compact** (`/compact` on Claude Code) compresses this context and seeds a fresh session with it. The **default**, at the bottom of the tree rather than the first reach.

Read [PHASE-BOUNDARIES.md](PHASE-BOUNDARIES.md) for the ordered tree: the five questions, the reasoning behind each branch, and why the primary-source cost makes **Continue** the one to rule out first. Make the decision **at** a boundary; mid-phase, continue or split the rest into subagents.

The durable stores between sessions:

- `/project-brain`: durable **cross-repo** initiative knowledge (core context, volatile STATUS, ADRs, research) in a git repo *outside* any code repo. Reach for it when an effort spans multiple repos or worktrees and must stay coherent between sessions.
- `/setup-home-repo`: set up or adopt a workspace's Home Repo, the optional companion to `/project-brain`. One-time, with an approval gate before any change.
- `/agent-staging`: the per-workspace drop zone where you and your agents leave files for each other across sessions (`agent-inputs\` and `agent-outputs\`).

## Research

Lightest first. Research feeds the main flow: take its output *into* `/grill-with-docs`; it doesn't replace the thinking.

- `/research`: delegate reading legwork to a **background agent**. It investigates a question against **primary sources**, then leaves a cited Markdown file in the repo. Keep working while it reads.
- `/deep-research` (Claude Code built-in): fan-out web searches, adversarially verify, synthesize a cited **Markdown** report.
- `/llmwiki-insights`: read an LLM-maintained wiki you already keep and turn it into prioritized findings about its subject.

## Prompting

- `/prompt-draft`: write a *new* prompt (system prompt, subagent prompt) from a task description, applying the 12-lever checklist from scratch.
- `/prompt-lint`: score, critique, and rewrite an *existing* prompt against the levers, including reasoning-extraction risk.

## Azure and cloud

Match the task, not the keyword.

| You're doing… | Skill |
|---|---|
| Boards work items: PBIs, Bugs, Tasks, sprint planning, standups (Claude Code only) | `/azure-boards-organiser` |
| *Authoring* Bicep test-first: offline RED→GREEN, WAF policy, snapshot gate | `/tdd` (its `references/bicep.md`) |
| What a Bicep template would cost per month, or what a change does to the cost | `/bicep-cost` |
| Raising a Request for Change (RFC) work item: BAU firewall/NSG changes and other subtypes | `/rfc` |

For live, read-only questions about deployed resources (subscriptions, resource groups, RBAC, policy, Monitor, Advisor, pricing), use the `azure` MCP tools rather than a skill.

## Version control

- `/worktree-janitor`: post-merge cleanup for a bare-worktree layout. It checks each worktree's merge status (GitHub, Azure DevOps, or the project-brain STATUS.md) and removes and branch-deletes only what is confirmed safe.
- `/jj`: working in a **Jujutsu** repo: making and describing changes, syncing, rewriting history, bookmarks, op-log recovery. Windows/pwsh-native. Doesn't fire in pure-git repos.

## Config and upkeep

- `/health`: audit your **agent setup**: Claude and Codex config drift, hooks, MCP, skills, memory, skill supply-chain security, AI-maintainability drift. Not for application code.
- `/refactor-agents-md`: split an overgrown AGENTS.md into a minimal root file plus linked category files.

## Standalone

Off the flows entirely.

- `/grill-me`: the same relentless interview as `/grill-with-docs`, but **stateless**: it saves nothing locally and builds no `GLOSSARY.md`. Reach for it when you are **not working in a working directory** (sharpening a plan, a design, a piece of writing). In a working directory, use `/grill-with-docs` instead.
- `/grilling` is the interview primitive itself: rounds, the frontier, facts are the agent's job and decisions are yours. `/grill-me` and `/grill-with-docs` are the two named ways in, and `/triage`, `/wayfinder` and `/improve-codebase-architecture` all run it internally. Reach for it directly only when you want the interview with no wrapper around it.
- `/prototype` is a small, throwaway program that answers one design question: does this state model feel right, or what should this UI look like. Throwaway is a constraint on how the code is written, not a promise to destroy it: the answer folds into the real code, and the prototype itself is kept as a **primary source** on a `prototype/<name>` branch out of main, pointed at from the implementation issue.
- `/to-questionnaire` comes in when the thing blocking you is in **someone else's** head, and writes them a questionnaire to fill in. It interviews you about the **send** (who it's going to, what you need back) and aims the questions at the gap. What comes back is material for `/grill-with-docs` or `/formalize-spec`.
- `/wizard` is for the steps only a **human** can take: provisioning infrastructure, setting up credentials or CI secrets, clicking through an unfamiliar third-party dashboard, running a one-off migration or cutover. It generates an interactive bash script that opens each URL, captures each value, and writes it into `.env` and GitHub secrets. Model-invoked, so the agent reaches for it the moment it hits a wall only you can pass.
- `/wait-what` is the corrective for a message that didn't land. Use it mid-conversation, inside any other skill, and the agent re-pitches what it just said with the context you were missing, in plain English, using the `GLOSSARY.md` vocabulary.
- `/teach`: learn a concept over multiple sessions, using the current directory as a stateful workspace.
- `/write`: de-AI and polish any prose another human reads: commit messages, code and config comments, PR and ticket text, READMEs, release notes. Not log or error messages.
- `/writing-for-agents` is the reference for writing documents agents consume: skills, AGENTS.md, pointed-at docs.
- `/i-have-adhd`: shape every reply for a reader with ADHD (next action first, numbered steps, visible wins) until you say "stop adhd mode".

## Precondition

`/setup-matt-pocock-skills`: run before your first engineering flow to configure the issue tracker, triage labels, and doc layout the other skills assume. Custom issue trackers also work.
