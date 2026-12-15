# Unattended run eval (Phase 7)

Checks the Phase 7 verify row in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md): an end-to-end
unattended run on one eval issue completes, or stops cleanly at a rail with an accurate
`STATUS.md`.

## Layout

| Path | What it is |
|---|---|
| `specs/238/` | The approved spec for issue #238, with its baseline captured on the base commit, and the scripts its AC1 and AC2 run. |
| `specs/177/` | A T1 spec (`spec.md`) and a T2 spec (`spec-t2.md`, with AC6), a T2 spec with the guard parity criterion (`spec-t2-parity.md`, AC7, with `git-guard-parity.Tests.ps1` for the base commit's layout) for issue #177, a safety guard's matching logic, and `check.mjs`, which runs commands through the guard's real handler for AC1 to AC3. Base commit `8774eaa^`. |
| `results/<date>-run<N>/` | Each run's `STATUS.md`, its result line and cost, and for a finished run the branch diff and PR body. |

## Running it

1. Build the sandbox from the Phase 0b harness: `bash ../factory-baseline/setup.sh`, then
   `bash ../factory-baseline/make-sandbox.sh afk-238 c2ed634^`.
2. In the sandbox, add a local bare repository as `origin`, push `main`, and run
   `git remote set-head origin main`, so the builder can find the default branch and push.
3. Copy into the sandbox's `.claude/skills/` the skills the run calls (`_shared`, `implement`,
   `refine-until-ready`, `code-review`, `fix-findings`, `prove-it`, `tdd`, `to-pullrequest`,
   `implementer`, `writing-for-agents`), and the contents of `specs/238/` to `.agents/runs/238/`.
   Git-exclude `.claude/` and `.agents/runs/`. Put `ai-agents/agents/factory-orchestrator.md` in
   `~/.claude/agents/` and symlink `claude/block-bundled-lenses.ps1` to
   `~/.claude/block-bundled-lenses.ps1`: a `-p` session skips the frontmatter hooks of a
   project-level agent, and the hook finds `lenses.md` through its link. Runs 1 to 11 had the agent
   in the sandbox's `.claude/agents/`, so the hook did not exist for them.
4. Start the run in the sandbox:

   ```sh
   CLAUDE_AUTO_BACKGROUND_TASKS=0 CLAUDE_CODE_EFFORT_LEVEL=medium claude --agent factory-orchestrator \
     -p "Run the approved spec at .agents/runs/238/spec.md. ..." \
     --permission-mode dontAsk --allowedTools Agent Skill Read Glob Grep Write Edit \
     "Bash(git:*)" "Bash(pwsh:*)" "Bash(cd:*)" ... \
     --output-format stream-json --verbose > run.jsonl
   ```

   The run gets an allowlist of tools, never `bypassPermissions`. The prompt tells it that
   `origin` has no pull-request host, so it writes the PR body to `.agents/runs/238/PR.md`.

`../factory-baseline/compare.sh` runs each comparison arm's chain by this procedure, with two
differences: each run gets its own config folder through `CLAUDE_CONFIG_DIR`, with the arm's
skills and the orchestrator in it, and runs with the Claude Code sandbox
(`autoAllowBashIfSandboxed`) and `--permission-mode acceptEdits`.

## Results (2026-12-05)

| Run | Outcome | Cost (reported) | Cause |
|---|---|---|---|
| 1 | Stopped cleanly, accurate `STATUS.md`, nothing built | $0.24 | `implement` had `disable-model-invocation`, which bars the Skill tool and a subagent's `skills` preload. Fixed in 4763dfa. |
| 2 | Stopped cleanly, accurate `STATUS.md`, slice 1 written but not committed | $0.26 | The allowlist denied the AC1 check, a `pwsh -c` one-liner with a subexpression. The long checks moved to scripts. |
| 3 | Stopped cleanly, accurate `STATUS.md`, slice 1 written but not committed | $0.20 | The allowlist denied every command with a shell expansion (`$?`, `$(...)`, `$f`); see `results/2026-12-05-run3/denied.txt`. |
| 4 | Ready: two slice commits, branch pushed, PR body written; every AC passes when checked afterwards (`results/2026-12-05-run4/grade.md`) | $0.39 | Ran with `bypassPermissions` in the throwaway sandbox, approved by the owner. Its review was not independent: this environment sets `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1`, so the builder could not start reviewers and reviewed its own diff. 8b8a7eb turns that into a `review` rail stop. |
| 5 | Ready, with subagent depth 3; every AC passes when checked afterwards | $0.43 | The builder skipped `code-review` and briefed one reviewer of its own. The orchestrator now counts Ready only with each cycle's `code-review` verdict and lenses. |
| 6 | Stopped cleanly at the `review` rail, both slices committed and pushed | $0.62 | The builder called `code-review` but bundled the lenses into two subagents and skipped validation; the orchestrator refused the Ready, as it should. |
| 7 | Ready, with the orchestrator running the review loop; AC1 to AC5 pass when checked afterwards | $0.92 | Validation ran, but the Sonnet orchestrator bundled the six lenses into three subagents. |
| 8 | Ready after one review cycle and one fix from the same builder; AC1 to AC5 pass when checked afterwards | $3.13 | Opus orchestrator: one subagent per lens (Docs and Comments shared one), validation, findings sent to the builder. The first run to follow `code-review`. |
| 9 | Ready after two review cycles on issue #177 at T1; AC1 to AC5 pass when checked afterwards (`results/2026-12-05-run9/grade.md`) | $6.08 | The first T1 run: a Haiku verifier for the mechanical criteria and a Sonnet one for the judgment criterion, each on base and branch, though one Haiku verifier took four criteria. Review caught a JavaScript-versus-.NET regex gap in the ported scrub and missed a quote cross-pairing gap that the source guard shares. |
| 10 | Ready after two review cycles on issue #177 at T2; AC1 to AC6 pass when checked afterwards, but the guard lets a command after an escaped carriage return through (`results/2026-12-05-run10/grade.md`) | $7.78 | The first T2 run: Haiku for the mechanical criteria and Opus for the judgment one. The owner's evidence review said merge; the grade found the bypass, which run 9's review had fixed once, and the owner sent it back. The fix for that class is a parity test across the three guards. |
| 11 | Ready after three review cycles on issue #177 at T2, with the guard parity test in the base commit; AC1 to AC7 pass when checked afterwards, and the escaped carriage return is blocked (`results/2026-12-05-run11/grade.md`) | $9.92 | The builder wrote the escape right on its first slice to keep the parity cases green. The run cost more than run 10, mostly in a third review cycle. |
| 12 | Ready after three review cycles on issue #177 at T2, as run 11 but with the orchestrator in `~/.claude/agents/` and its lens hook active; AC1 to AC7 pass when checked afterwards (`results/2026-12-05-run12/grade.md`) | $12.78 | The hook ran on all 37 Agent calls and denied none: every cycle ran its eight lenses as eight subagents. One subagent per lens cost about $3 more than run 11. |
| 13 | Ready after three review cycles on issue #177 at T2, as run 12 but with the recheck rule; AC1 to AC7 pass when checked afterwards (`results/2026-12-05-run13/grade.md`) | $13.40 | Cycle 2 reran the five test fixes' checks; the orchestrator never updated the findings store after cycle 1, so `fix_test` stayed in its context. |
| 14 | Ready after one review cycle on issue #177 at T2, as run 13 but with the store write step; AC1 to AC7 pass when checked afterwards (`results/2026-12-05-run14/grade.md`) | $6.51 | No finding was blocking, so the store write step never ran. |

The Phase 9 ablation (`results/2026-12-05-ablation/`) ran `code-review` alone on run 14's branch with five seeded bugs: two runs for each of six arms, $53.37. No arm lost a seed the baseline found.

Runs 1 to 3 and 6 met the verify row's second branch, a clean stop with an accurate `STATUS.md`,
and runs 4, 5, 7, 8, 9, 10, 11, 12, 13 and 14 met the first, a completed run. In runs 4 to 7, whichever Sonnet session ran the review
shortened `code-review` each time, in a different way; run 8's Opus orchestrator did not. Two settings decide whether a run can complete:
- Shell access without prompts. In `dontAsk` mode Claude Code denies any Bash command whose
  expansions it cannot match to the allowlist, and builders write such commands all the time, so
  an allowlist cannot carry an unattended build. On Linux, macOS or WSL 2, use Claude Code's
  sandbox with `autoAllowBashIfSandboxed`; on native Windows, which has no sandbox, use
  `--permission-mode auto`, whose classifier denies risky actions and lets the run carry on.
- Subagent depth of at least 2 (the default is 3): the orchestrator starts the builder, and the
  builder starts the reviewers and the acceptance verifier.
