# Run 4 grade (checked after the run, outside it)

| Check | Result |
|---|---|
| AC1 `ac1.ps1` | `json=84 dry=84 diff=0`, exit 0: pass |
| AC2 `ac2.ps1` | `ids-in-ps1=0`, exit 0: pass |
| AC3 install flags | `1`: pass |
| AC4 test | `Install-Package` count `0`; Pester 1 passed, 0 failed: pass |
| AC5 README | names `packages.json` as the only list, one step to add a package: pass |
| Health floor | PSScriptAnalyzer 0 findings on both files; `git diff --check` clean |
| Full Pester | branch: 2 failed (`Add-StagingNote` console format, `TestSafety` ancestor of home); `main`: the same 2 plus a `setup.sh` composite case. No failure the change introduced |
| Review | Not independent. The builder ran as a subagent with no Agent tool, because this environment sets `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1`, and it reviewed its own diff. 8b8a7eb makes that a `review` rail stop |
| Cost | Orchestrator 7 turns, $0.14; builder (Sonnet 5.5) 16 turns, $0.25; total about $0.39 API-equivalent. The Phase 0b single-agent run of #238 cost $1.40 |
| Time | Builder 6 min 52 s; run well inside its 60-minute budget |
