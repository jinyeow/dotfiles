# Dotfiles

Personal cross-platform dotfiles and agentic-coding tooling (Claude Code / Codex / Pi skills, agents, hooks). This glossary covers vocabulary specific to the agent-workflow tooling in this repo — not general programming terms.

## Language

**Frontier**:
The set of tickets in a ticket breakdown whose blockers are all done — the tickets that can start right now. Defined by the `to-change-plan` skill when it publishes tickets.
_Avoid_: Ready tickets, unblocked tickets

**Generation-time gap**:
A quality problem that occurs because a skill produces text as a side effect of some other task ("open a PR", "create a ticket") whose task frame never matches a prose-quality skill's trigger description, so the auto-trigger never fires. Closed only by having the producing skill explicitly call the prose-quality skill as a step in its own flow — not by broadening the prose-quality skill's trigger description.
_Avoid_: Detection gap (the opposite case: a human or reviewer re-reading finished text and noticing it after the fact, which auto-trigger broadening *does* help with)

**Tell Catalog**:
The `write` skill's pattern-matching layer (`references/write-en.md`): a catalog of AI-sounding wording (filler phrases, formulaic structures, vague declaratives, em-dashes, and similar) to scan for and cut. Applies to any text another human will read, down to a single sentence — commit messages, code comments, config comments, in-repo docs, PR and ticket descriptions included. Does not apply to auto-generated boilerplate, test fixture/sample data, log messages, or error messages.
_Avoid_: de-AI checklist, tell removal (the skill explicitly rejects "checklist" framing — see its Core Stance)

**Document Modes**:
The `write` skill's second layer: its four Modes (Long-form Article, Release Note Template, Document Review, Paragraph Coherence), each doing a different kind of prose-document work — structural cuts, templating, a review checklist, flow diagnosis. Fire only on genuine prose documents — reports, docs, README, release notes, articles — never on single-line artifacts like a commit message or code comment.
_Avoid_: prose polishing, structural pass (the skill already uses "polish" for a different, sentence-level meaning, and "structural" only describes one of the four Modes)

**OKF bundle**:
The Open Knowledge Format (Google, v0.2) unit a single `okf_version` declaration governs. Per `project-brain`'s adoption (#195), the whole brain (a brain repo such as `<scope>/brain/`, or the Home Repo's `gateroom/brain/` folder) is one bundle. Its root `index.md` declares `okf_version: "0.2"`; per-initiative directories (`initiatives/<id>/`) are not separate bundles and get no `index.md` of their own.
_Avoid_: brain (ambiguous: could mean the repo, an initiative, or the concept generally); OKF instance

**OKF concept**:
A single Markdown file with a `type:` frontmatter field, per the Open Knowledge Format. Every non-reserved `.md` file under a brain (`core.md`, `STATUS.md`, `adr/*.md`, `research/*.md`, `reports/*.md`) is a concept; `index.md` and `log.md` are reserved filenames and are not concepts.
_Avoid_: document, page (too generic — "concept" is OKF's own term and is what a consumer routes on via `type:`)

**Workspace**:
One `brains.json` scope plus its brain, such as all work under `~/work/`. A workspace may also have a Home Repo. In a workspace with a Home Repo, every work item is an initiative. Without one, single-directory work keeps its brain in-repo under `.claude/brain/`.
_Avoid_: area, brain area (the word "area" keeps one meaning: a group of repos in a `repos/<area>.md` pointer file)

**Home Repo**:
An optional git repo directly inside a workspace's scope folder that holds `AGENTS.md`, a `CLAUDE.md` pointer, `repos/` pointer files, a `wiki/`, workspace-only `skills/`, and the `brain/` folder. The `AGENTS.md` carries the workspace default tracker under Work tracking. See `docs/adr/home-repo-is-workspace-brain.md`.
_Avoid_: hub repo, meta repo, brain repo (the brain is only the `brain/` folder inside it)

**Verification run**:
The run that proves an acceptance criterion: the artifact as it ships, driven through its public surface in a Scenario, with its command, exit code and key output as the evidence. A CLI runs its published binary, a skill runs a real agent. A test-runner call is never one. See `docs/adr/verification-means-a-real-run.md`.
_Avoid_: command or surface, check, proof run

**Regression test**:
The test that guards an acceptance criterion's behaviour in CI, named in the criteria table next to its Verification run, or `none`. It never counts as verification on its own.
_Avoid_: acceptance test, verification test

**Scenario**:
A runnable case of a repo's verification skill, started by its scenario command (in this repo, `verify.ps1 scenario <name>`). It prints the transcript that is a Verification run's evidence.
_Avoid_: acceptance harness, scenario harness (in this repo, harness means the agent harness or an eval harness)

**gateroom**:
The fixed name of the Home Repo in every workspace, so skills and docs describe one layout.
_Avoid_: other Home Repo names such as `home` or `hub`
