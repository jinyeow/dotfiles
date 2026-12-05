# Unattended run eval (Phase 7)

Checks the Phase 7 verify row in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md): an end-to-end
unattended run on one eval issue completes, or stops cleanly at a rail with an accurate
`STATUS.md`.

## Layout

| Path | What it is |
|---|---|
| `specs/238/` | The approved spec for issue #238, with its baseline captured on the base commit, and the scripts its AC1 and AC2 run. |
| `results/<date>-run<N>/` | Each run's `STATUS.md`, its result line and cost, and for a finished run the branch diff and PR body. |

## Running it

1. Build the sandbox from the Phase 0b harness: `bash ../factory-baseline/setup.sh`, then
   `bash ../factory-baseline/make-sandbox.sh afk-238 c2ed634^`.
2. In the sandbox, add a local bare repository as `origin`, push `main`, and run
   `git remote set-head origin main`, so the builder can find the default branch and push.
3. Copy into the sandbox's `.claude/skills/` the skills the run calls (`_shared`, `implement`,
   `refine-until-ready`, `code-review`, `fix-findings`, `prove-it`, `tdd`, `to-pullrequest`,
   `implementer`, `writing-for-agents`), `ai-agents/agents/factory-orchestrator.md` into
   `.claude/agents/`, and the contents of `specs/238/` to `.agents/runs/238/`. Git-exclude `.claude/` and
   `.agents/runs/`.
4. Start the run in the sandbox:

   ```sh
   CLAUDE_CODE_EFFORT_LEVEL=medium claude --agent factory-orchestrator \
     -p "Run the approved spec at .agents/runs/238/spec.md. ..." \
     --permission-mode dontAsk --allowedTools Agent Skill Read Glob Grep Write Edit \
     "Bash(git:*)" "Bash(pwsh:*)" "Bash(cd:*)" ... \
     --output-format stream-json --verbose > run.jsonl
   ```

   The run gets an allowlist of tools, never `bypassPermissions`. The prompt tells it that
   `origin` has no pull-request host, so it writes the PR body to `.agents/runs/238/PR.md`.

## Results (2026-12-05)

| Run | Outcome | Cost (reported) | Cause |
|---|---|---|---|
| 1 | Stopped cleanly, accurate `STATUS.md`, nothing built | $0.24 | `implement` had `disable-model-invocation`, which bars the Skill tool and a subagent's `skills` preload. Fixed in 4763dfa. |
| 2 | Stopped cleanly, accurate `STATUS.md`, slice 1 written but not committed | $0.26 | The allowlist denied the AC1 check, a `pwsh -c` one-liner with a subexpression. The long checks moved to scripts. |
| 3 | Stopped cleanly, accurate `STATUS.md`, slice 1 written but not committed | $0.20 | The allowlist denied every command with a shell expansion (`$?`, `$(...)`, `$f`); see `results/2026-12-05-run3/denied.txt`. |

Each run met the verify row's second branch: a clean stop with an accurate `STATUS.md`. None
completed. In `dontAsk` mode Claude Code denies any Bash command whose expansions it cannot
match to the allowlist, and builders write such commands all the time, so an allowlist cannot
carry an unattended build. Claude Code's OS sandbox with `autoAllowBashIfSandboxed` is the
intended fix, but it stays off in this cloud container (`IS_SANDBOX` and `CLAUDE_CODE_REMOTE`
are set), and `bypassPermissions` is refused here. A completing run needs a machine where the
sandbox runs, or a throwaway container where the owner allows `bypassPermissions`.
