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
| `grade.sh` | Diff, line counts, all checks, and the reference PR's changed tests run against the arm. |
| `judge-prep.sh` | Assigns the arms to X and Y by coin flip and stages the judge's inputs. |
| `cost.sh`, `summary.sh`, `usage.sh` | API-equivalent cost and agent time from the subagent transcripts. |
| `verify-fallback.patch` | Lets `verify.ps1` run Pester on snapshots older than the shard script. |
| `results/` | The run ledger, per-stage costs, the cost and time summary, verdicts, and each pipeline review's notes, claims and findings. |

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
