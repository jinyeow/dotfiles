# Factory baseline eval

The harness and results of the Phase 0b baseline eval in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md) (section 6). It replays
closed issues from each fix PR's parent commit through two arms and scores them with a blind judge:

- Single arm: one agent gets the issue and builds it.
- Pipeline arm: the current flow. An implementer builds with `tdd`, review lenses read the diff,
  validators check each claim, and one fixer fixes every validated finding (`implement-spec` step 7).

- Builder arm (Phase 4): one builder builds with `implement`, one reviewer acts as every lens, and
  blocking findings go back to the same builder (`builder-brief.md`, `review-brief.md`,
  `builder-fix-message.md`). `judge-prep.sh N builder pipeline` compares it with the pipeline arm.

Results for the 2026-12-04 runs are in the design doc and in [`results/`](results/); the builder
arm's are in [`results/phase4/`](results/phase4/).

## Layout

| Path | What it is |
|---|---|
| `setup.sh` | Rebuilds `/home/user/eval-tools` from this folder and the repo's `ai-agents/` and `.agents/skills/verify-dotfiles/`. The scripts and prompts name that path, so agents can read them from any sandbox. |
| `issues.tsv` | Issue, fix PR and merge commit for each replayed issue. |
| `issues/`, `ac/` | The task text each arm got, and the acceptance criteria frozen from the issue text for the judge. |
| `brief.md` | Shared task brief for both arms. |
| `lens-brief.md`, `fixer-brief.md` | Pipeline prompts for a review lens and for the fixer. |
| `builder-brief.md`, `review-brief.md`, `builder-fix-message.md` | Builder-arm prompts: the build, the one-context review, and the findings sent back to the builder. |
| `judge.md` | Blind judge instructions and the JSON it returns. |
| `make-sandbox.sh`, `make-ref.sh` | A history-free snapshot of a commit, and the reference fix applied to its parent. |
| `baselines.sh` | Runs the checks on each starting snapshot and grades each reference fix. |
| `facts.sh` | The facts file a review starts from (check results for the arm's head). |
| `grade.sh` | Diff, line counts, all checks, and the reference PR's changed tests run against the arm. It grades the branch a run pushed to its bare origin, even when the run ended on main. |
| `compare.sh`, `compare-report.sh` | The before-and-after comparison of the factory skills and its report (see "Comparing skills before and after"). |
| `compare-wsl.ps1` | Runs `setup.sh`, `compare.sh` and `compare-report.sh` in WSL 2 from Windows, after it installs their tools there. |
| `fixtures/compare/` | One `plan.tsv` and `runs.tsv` per verdict of the report's decision rule, for `tests/factory-compare.Tests.ps1`. |
| `fixtures/judge-check/` | The judge folder the `compare.sh` preflight judges, with one arm that ships a defect (see "Comparing skills before and after"). |
| `task-tools.tsv` | The tools a task's hidden checks need beyond the ones every run needs, for the `compare.sh` preflight. |
| `hidden/` | Real-run checks for the comparison tasks, frozen before any run and never shown to an arm (see "Hidden checks"). |
| `judge-prep.sh` | Assigns the arms to X and Y by coin flip and stages the judge's inputs. |
| `cost.sh`, `summary.sh`, `usage.sh` | API-equivalent cost and agent time from the subagent transcripts. |
| `prices.jq` | The per-model token prices that `cost.sh` and `compare.sh` both use. |
| `verify-fallback.patch` | Lets `verify.ps1` run Pester on snapshots older than the shard script. |
| `results/` | The run ledger, per-stage costs, the cost and time summary, verdicts, and each pipeline review's notes, claims and findings. |

## Hidden checks

`hidden/run.sh N TARGET` runs the hidden checks for issue N on TARGET: a commit of
`/home/user/dotfiles`, or the directory of an arm's checkout (its committed HEAD). Each check runs
from a fresh export of that tree, drives the shipped tool through its public surface, and prints
the command, its output and its exit code. `run.sh` exits 1 when a check fails. A check exists
only where it fails on the issue's parent and passes on its reference merge. The criteria with
no check are left to `grade.sh` (the reference PR's tests and `verify.ps1 all`) and the blind
judge.

| Issue | Checks | Left to `grade.sh` and the judge |
|---|---|---|
| #240 | AC2: the installed guardrail scripts block their cases. AC3: the merged `hooks.json` hooks block them as Codex runs them. AC5: `codex/README.md` no longer describes the gap (read). | AC1 already holds on the parent. AC4 is about the tests. AC6 is the health floor. |
| #177 | AC1 and AC2: `evals/afk/specs/177/check.mjs` through the real `tool_call` handler. | AC3: the parent and the reference give the same verdict on every case, and both block `--force-with-lease` and allow `branch --delete --force`, which the frozen criterion asks the other way. AC4: the reference keeps the `@mariozechner` name. AC5 is about the tests. AC6 is the health floor. |
| #143 | AC1: the full-profile config enables `bicep-ls` only when it is on PATH. AC2: the loaded user config and the README sample have no `bicep_lsp_path`. AC5: the README table row (read). | AC3 and AC4 are records in the run's report. AC6 is the health floor. |
| #238 | AC1: a package added to `packages.json` appears in the dry run, every listed package is installed, and `evals/afk/specs/238/ac2.ps1` finds no ID in `packages.ps1`. | AC2 to AC5 hold on the parent or are records. `evals/afk/specs/238/ac1.ps1` is not reused: it reads the parent's dry-run line format and fails on the reference's `--id` format. |

The #143 checks need Neovim 0.12 on PATH and reach GitHub for the plugins; parser downloads
that fail do not stop them.

## Comparing skills before and after

`compare.sh` measures whether real-run verification is worth its cost. The old arm runs the
skills at the branch's merge-base with `origin/main`, the new arm the skills at its head. Each
arm runs the full chain headless from the issue's parent: `/formalize-spec`, `/to-change-plan`,
then the `factory-orchestrator` agent, which ends with `/to-pullrequest` and writes the PR body
to `.agents/runs/<n>/PR.md`. It runs issues #240 and #177 at T1 and #143 and #238 at T0, three
times per arm. #238, a refactor, is the control where tests should be enough. Both arms get the
same issue text, tier, models, effort, permissions and Claude Code version; each run gets a fresh
config folder (`CLAUDE_CONFIG_DIR`) that links that arm's skills.
Each stage sets `CLAUDE_AUTO_BACKGROUND_TASKS=0`. Without it, `claude -p` moves a subagent that
runs past two minutes to the background, the orchestrator ends its turn, and the builder is
stopped before the review loop runs. Each stage also sets `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0`.
Without it, `claude -p` stops a subagent that the orchestrator started in the background 10
minutes after the orchestrator's last turn, and the run ends with no PR and no stopped STATUS.md.

Run it after the branch passes the ready gate and before merge, in the `dotfiles` cloud
environment with Claude Code signed in and `jq`, `pwsh`, `node`, Neovim 0.12, `shellcheck`, `bwrap`,
`socat` and a C compiler on PATH (orgmode builds its parser when Neovim starts, and the #143 hidden checks
start Neovim), and git 2.54 or later and stylua 2.5.2 in `/opt/factory-tools`, which that environment's
setup script installs. Without them `verify.ps1` reports Pester and stylua as missing, the hidden
tests do not run and the judge gets no checks. The stages rely on the Claude Code sandbox to
allow their commands, and on Linux the sandbox needs bubblewrap and socat. If your global git
config signs commits through a local service, the sandbox blocks it: set `GIT_CONFIG_GLOBAL` to a
copy without the signing keys.

1. `bash evals/factory-baseline/setup.sh`
2. `bash evals/factory-baseline/compare.sh --reps 3`. It stops when the ledger passes
   `COMPARE_CAP_USD` (default 500). A rerun of the same two commits goes on in the folder whose
   `arms.tsv` names them and skips the runs `runs.tsv` already holds. Ledger rows of a pair that
   stopped before its `runs.tsv` rows get an `aborted-` stage prefix: the cap counts them, the
   run's cost does not. It also stops, with exit 3, right after a stage that ends on Claude Code's
   usage limit or a failed sign-in. Both arms of that pair get a `setup-error` row; run it again
   after the reset or the new sign-in, and that start removes the rows and runs the pair again.
3. `bash evals/factory-baseline/compare.sh --rejudge`, when a run has a pair whose judge reply has
   no scores. It grades and judges each such pair again from its trees in `/home/user/eval-runs`
   and runs no chain.
4. `bash evals/factory-baseline/compare-report.sh evals/factory-baseline/results/compare/<date>`

Before its first stage, `compare.sh` runs a preflight. It stops at the first check that fails,
prints `Preflight failed: <check>: <detail>` and exits 4, before it writes anything to `runs.tsv`
or `ledger.tsv`. The checks, cheapest first:

- `tools`: the tools every run needs, including a C compiler, and each harness file from
  `setup.sh` that `compare.sh` uses. It names all the missing ones at once.
- `task`: the tools in `task-tools.tsv` for each planned task, such as `bicep-ls` and `dotnet` for
  #143.
- `claude version`: the version the results folder's earlier runs used, from its
  `claude-version.txt`.
- `sign-in`: a short haiku session that must end in a result that is not an error. It runs on
  every start and every `--rejudge`.
- `judge`: the opus judge on `fixtures/judge-check/`, whose reply must score both arms. It runs on
  the first start of a results folder and on every `--rejudge`, and costs about 1 USD.

`COMPARE_TASKS` names the tasks to plan (default `240 177 143 238`); leave out a task whose tools
the machine lacks. A rerun adds its tasks to the folder's `plan.tsv` and drops none, and
`--rejudge` checks only the tools of the tasks it judges again. A task `compare.sh` does not know
is a usage error, exit 2. The preflight transcripts go to the results folder's `preflight/`.

`COMPARE_TOOLS_DIR` and `COMPARE_RUNS_DIR` move the harness and runs folders that `compare.sh`
reads from `/home/user/eval-tools` and `/home/user/eval-runs`, for the tests. `setup.sh`,
`make-sandbox.sh`, `grade.sh` and `judge-prep.sh` keep the fixed paths, so leave both unset for a
real run.

On Windows, `pwsh evals/factory-baseline/compare-wsl.ps1 -Branch <branch>` installs these tools in a
WSL 2 Ubuntu distro and runs steps 1, 2 and 4 there. A rerun skips the steps that are done. It does
not install `bicep-ls` or `dotnet`, which #143 needs, so the preflight stops a default run there:
set `COMPARE_TASKS="240 177 238"` and `WSLENV=COMPARE_TASKS/u` first, or install both in the distro.

Sign the runs in with a long-lived token: run `claude setup-token` and set `CLAUDE_CODE_OAUTH_TOKEN`
to the token it prints (from Windows, also set `WSLENV=CLAUDE_CODE_OAUTH_TOKEN/u` so WSL gets it).
Without it, each run copies the `/login` credentials, and once one run refreshes them, the later
runs fail with "OAuth session expired and could not be refreshed".

Git ignores `transcripts/`, `preflight/` and the judge transcripts; the TSV files and `report.md` are tracked.
`plan.tsv` lists the planned runs; the report names each planned run with no `runs.tsv` row as
not run. Each old and new pair of one task and rep gets the hidden checks, `grade.sh` and one blind
judging. The judge also reads both hidden check transcripts and both PR bodies. The PR bodies show
each arm's evidence format, so the judge is blind to the arm's name only.

`results/compare/<date>/runs.tsv` has one row per run:

| Column | What it holds |
|---|---|
| `task`, `arm`, `rep` | The issue, `old` or `new`, and the repetition. |
| `outcome`, `note` | `shipped` (a PR body), `rail` (a stopped `STATUS.md`; the note names the rail), `setup-error` (a stage blocked by the usage limit or a failed sign-in; the note names the stage) or `missing` (the note says why, for example a judge reply with no scores). |
| `escaped` | Escaped HIGH or MED defects, from the judge: each failing hidden check or hidden test and each HIGH or MED introduced problem, one root cause counted once. A hidden test that fails only on a name the arm chose differently does not count. |
| `judge_ac_pass` | Criteria of `ac/<n>.md` the judge rates pass. |
| `caught` | Defects caught before the PR: findings the run's review loop set to `fixed`, verification failures included, counted once per fingerprint from the run's findings stores: those in its config folder and those it writes under its sandbox's `.agents` folder. |
| `ev_real`, `ev_test`, `ev_missing` | The arm's own spec criteria whose PR evidence row is a real run, only a test-runner call, or missing (no row, a blank cell, or a cell that says pending, `after merge` or `attended` outside its commands). |
| `false_pass` | PR evidence rows that report a pass for behaviour a failing hidden check or hidden test covers, from the judge. |
| `usd`, `usd_verify` | API-equivalent USD for the three stages, priced per message model with `prices.jq`, and the part spent in subagents whose Agent call names verification. `ledger.tsv` lists tokens from unpriced models. |
| `seconds` | Critical-path seconds: the three stages' wall time, which run one after another. |
| `ledger`, `transcript` | The run's rows in `ledger.tsv` and its folder under `transcripts/`. |

The report counts shipped runs for the quality metrics, and shipped and stopped runs for cost
and time; it lists the runs stopped by a rail, those stopped by the machine (`setup-error`, counted
like missing runs) and the missing runs on their own. Its decision rule was fixed before any
run. The extra verification is worth it when (1) the new arm's total escaped HIGH and MED defects
is lower than the old arm's, (2) no task has a higher mean escaped-defect count in the new arm,
and (3) the new arm has no false-pass evidence row. When the arms' min-to-max ranges of escaped
defects overlap on every task, the verdict is `inconclusive`. The report gives the extra USD per
escaped defect avoided next to the verdict. Three runs per arm detect large effects only.

## Running it

Run it in a cloud session on the `dotfiles` environment, so that the checks have their tools.

1. Run `evals/factory-baseline/setup.sh`. It needs a full-history clone at `/home/user/dotfiles`, and
   unshallows a shallow one.
2. For each issue in `issues.tsv`, run `make-sandbox.sh N-single PARENT`,
   `make-sandbox.sh N-pipeline PARENT`, `make-sandbox.sh N-base PARENT` and `make-ref.sh N MERGE`,
   where `PARENT` is `MERGE^1`. Then run `baselines.sh`.
3. Start the agents as subagents from one orchestrating session. Append a row to
   `/home/user/eval-runs/ledger.tsv` for each one: issue, arm, stage, model, tokens, tool uses,
   seconds and transcript id. The prompts, with `N` and paths filled in:
   - Single arm: "Read /home/user/eval-tools/brief.md and follow it, with SANDBOX = ... and
     ISSUE_FILE = /home/user/eval-tools/issues/N.md. The issue file is the task."
   - Pipeline implementer: the same line with "The issue file is your ticket.", then an instruction
     to read `agents/implementer.md`, `skills/tdd/SKILL.md` and `skills/implementer/SKILL.md` under
     `/home/user/eval-tools`, build with `tdd`, and end with the implementer's report shape.
   - Lens: "Read /home/user/eval-tools/lens-brief.md and follow it, with LENS, LENS_HEADING,
     SANDBOX, BASE (the snapshot's root commit), FACTS and ISSUE_FILE." Run `facts.sh N-pipeline`
     first. Standards, Spec and Bugs always run. Tests, Docs, Performance, Architecture and Security
     run on the triggers in `ai-agents/skills/_shared/lenses.md`, with Security on Opus.
   - Validator: the "Validation pass" section of `lenses.md`, over a claims file written from the
     lens notes (see `results/reviews/*/claims-*.md`).
   - Fixer: "Read /home/user/eval-tools/fixer-brief.md and follow it, with SANDBOX, ISSUE_FILE and
     FINDINGS."
   - Judge: "Read /home/user/eval-tools/judge.md and follow it, with JUDGE_DIR, X_TREE and Y_TREE.
     Reply with only the JSON it asks for." Run `grade.sh` on both arms and `judge-prep.sh N` first;
     `key-N.txt` unblinds it.
4. Set `EVAL_TRANSCRIPTS` to the session's tasks folder, where each subagent's transcript is
   `<id>.output`, and run `summary.sh`. Transcripts only last as long as the session, so export
   `cost.sh` output before it ends.

The 2026-12-04 run used `ai-agents/` as of commit 8fbd38d, the definitions this folder's
`setup.sh` copies. Re-running against a later commit measures the pipeline as defined there.
