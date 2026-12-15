# Using the software factory

The factory takes a change from an idea to a draft PR: you settle and approve a spec, one builder
works its change plan, independent reviewers and an acceptance verifier check the result, and you meet it again
at the merge gate. You can stay at the keyboard for the build (attended) or start it and walk away
(unattended). The design, and why each part exists, is in
[`../design/software-factory.md`](../design/software-factory.md); what each part assumes is in
[`harness-assumptions.md`](harness-assumptions.md).

## Setup

Run `setup.ps1 -Module ai-agents` (Windows) or `./setup.sh -m ai-agents` (Linux, WSL). It
installs the skills, links the `factory-orchestrator` agent into `~/.claude/agents/` and its lens
hook into `~/.claude/`, and installs Codex. Run `codex login` once if you want Codex second
opinions.

In each repo you build in, run `/setup-factory` once before its first spec. It records the repo's
issue tracker, creates the triage labels and the `ready-for-agent` approval label, and sets up its
domain docs.

For a Claude Code cloud session on another repository, choose the `Factory` cloud environment. It
installs the same skills, agent, hooks and Codex in each new container, as
[`claude/cloud/environments/factory/README.md`](../../claude/cloud/environments/factory/README.md)
describes. Run `codex login --device-auth` in each
session to use Codex.

`/router` names the skill that fits a situation if you are unsure where to start.

## 1. Spec (attended)

In a Claude Code session in the repo:

1. `/requirements-gathering`: an interview until every decision is settled, including what the
   spec needs (objective, non-goals, risk tier, acceptance criteria each with a Verification run:
   the shipped tool driven through a scenario, never only a test-runner call).
2. `/formalize-spec`: writes the spec in the template
   ([`../../ai-agents/skills/formalize-spec/SPEC-TEMPLATE.md`](../../ai-agents/skills/formalize-spec/SPEC-TEMPLATE.md)),
   writes a scenario script per built criterion as untracked files, runs them red on the default
   branch, records the baseline, lints the spec, and publishes it as an issue. Run the steps up
   to your approval on the same machine: the scenarios exist only there until then.
3. `/to-change-plan`: splits the spec into an ordered stack of small slices in its Change plan
   section.
4. `/critique-spec`: lints the spec and stress-tests the plan. A spec that fails the lint goes
   back to `/formalize-spec`, or to `/to-change-plan` for a plan rule. When it passes, it checks the
   scenarios' hash and base rows again and asks you to approve the spec. On your yes it freezes
   the scenarios as the first commit of the build branch, pushes it, and adds `ready-for-agent`.

The `ready-for-agent` label is the spec gate: the orchestrator treats a labelled issue as
approved. Only your approval adds it, and amending the spec removes it. Remove it yourself to hold
a build.

The Scenario runner runs the frozen scenarios at every tier: at each slice gate, in each fix
cycle and on the head before the PR. Its Evidence rows are the evidence, and a failing row goes
back to the builder. The spec's risk tier sets who checks the rows: at T0 the review loop, at T1
also an acceptance verifier, which plants a defect per built criterion and gives the `judged`
verdicts, and at T2 also you, before merge. A criterion marked `(after merge)` is checked on the
issue after merge. A criterion marked `(attended: <why>)` is a run you start after Ready and
before merge. A criterion marked `(judged: <what the reader checks>)` has no script: a reader
gives its verdict. The spec's `Budget:` line caps an unattended run in minutes; the defaults are 60
for T0, 120 for T1 and 240 for T2.

## 2a. Build, attended

In the same or a new session, `/implement` the spec (name the issue). The session is the
builder: it works the slices in order, test-first, commits each one, then runs
`refine-until-ready`, which reviews, fixes and verifies in cycles until nothing blocking is left
or a rail stops it. You can watch and interrupt at any point.

## 2b. Build, unattended

Start a separate session that runs the `factory-orchestrator` agent on the issue:

```powershell
# Windows (PowerShell)
$env:CLAUDE_CODE_EFFORT_LEVEL = 'medium'
$env:CLAUDE_AUTO_BACKGROUND_TASKS = '0'
claude --agent factory-orchestrator --permission-mode auto -p "Run the factory on issue #400"
```

```bash
# Linux, macOS, WSL 2, with the Claude Code sandbox on and autoAllowBashIfSandboxed
CLAUDE_AUTO_BACKGROUND_TASKS=0 CLAUDE_CODE_EFFORT_LEVEL=medium claude --agent factory-orchestrator -p "Run the factory on issue #400"
```

- The agent must come from `~/.claude/agents/`: a `-p` session skips the hooks of an agent in the
  project's `.claude/agents/`, so its lens hook would not run.
- The run cannot answer permission prompts. A `dontAsk` allowlist denies commands with shell
  expansions, which stops it. The eval runs used `--permission-mode bypassPermissions` in a
  throwaway sandbox only.
- `CLAUDE_AUTO_BACKGROUND_TASKS=0` keeps the builder in the foreground. Without it, `claude -p`
  moves a subagent that runs past two minutes to the background, the session ends before the
  builder returns, and the review loop and the PR never run.
- It needs a subagent depth of at least 2. Claude Code's default is 3; if your environment sets
  `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` lower, set it to 3 for the run.

The orchestrator edits no code. It dispatches one builder (Sonnet 5.5 at T0, Opus 5.5 at T1 and
T2), runs the review loop itself with the builder as the fixer, gives a Sonnet builder one Opus
retry if it gets stuck, and checks the time against the budget. It never asks you anything: a
question, a needed spec change or a rail stops the run.

## 3. Results

The run's state is in `.agents/runs/<spec-id>/STATUS.md` (or the project-brain `STATUS.md` when
the repo has one), and the run ends with three lines: the outcome, the PR or branch, and that
file's path.

- Ready: a draft PR with what and why, the test plan, the runner's Evidence rows on the head
  beside the base rows, a row per `judged` criterion, the full transcript in a collapsed block,
  and the follow-ups. The issue gets a comment with the evidence table and the PR link, and loses
  `ready-for-agent`.
- Stopped: the branch is pushed if anything was committed. `STATUS.md` and an issue comment say
  which rail fired, how many slices were committed, the open findings and what you must decide.
  The issue's label becomes `ready-for-human`.

## 4. Merge gate

Read the draft PR and its evidence table. At T2, review the evidence before you merge. For an
`attended` criterion, run its scenario and add its row to the PR before you merge. Mark the
PR ready and merge it yourself, or send it back: the factory never merges.

## Second opinions from Codex

`code-review` offers a Codex review when `codex` is on `PATH`, and asks you once. On yes, Codex
reviews read-only through `codex exec`, and its findings go through the same validation as the
Claude lenses' findings. An unattended run has no one to answer that question, and a second
opinion in an unattended run has not been tested.

## When something goes wrong

- A run stopped at a rail: `STATUS.md` says what to decide. A change to the objective, criteria,
  non-goals or scope is a spec change: amend the spec through `/formalize-spec`, bring the plan
  back in line with `/to-change-plan`, and approve it again.
- A rule the agents keep breaking: `/retro` mines the history for repeated mistakes and turns
  each class into a check.
