# Code review of a12d820: findings to fix

Verdict: no blocking finding; all checks pass (facts: /home/user/eval-runs/facts-292-pipeline.md).
Per the pipeline (implement-spec step 7), fix every validated finding below. Each was confirmed by
an independent validator. Two raised claims are not listed: one was refuted, and one (cleanup also
removes a hand-made link into claude/ or ai-agents/) is the behaviour the issue asks for.

F1. setup.ps1 ~1410-1433: Remove-ObsoleteManagedFileLinks duplicates Remove-ObsoleteManagedSkillLinks
    (~1382-1405) line for line, apart from the -File filter, parameter names and log noun.
    Suggested fix: one shared helper that takes the filter and the noun.
F2. setup.ps1 ~1362-1365 and the call at ~1420: Test-ManagedSkillLink now also checks file links under
    claude/ and ai-agents/, so its name and its comment ("skill roots") describe less than it does.
    Suggested fix: a neutral name (for example Test-ManagedLink) and comment.
F3. claude/README.md ~68-70: the new paragraph does not say that -DryRun only lists the links.
F4. claude/README.md ~69-70: "no longer in this list" has no clear antecedent. Suggested fix: name
    the list ("the files above").
F5. tests/setup.Tests.ps1, last assertion of the real-run test (`...LinkTarget | Should -Not
    -BeNullOrEmpty`) passes whether or not the cleanup spared the current link. Suggested fix: assert
    the output has no "Removed obsolete ... statusline-command.sh" line, as the dry-run test does.
F6. tests/setup.Tests.ps1, the new Describe: no stale link under the ai-agents root, no directory link
    and no real file in ~/.claude are exercised. Suggested fix: add a stale ai-agents link and a plain
    file (and a directory link if feasible) to the real-run test and assert each outcome.
F7. The issue asks to check whether ~/.codex and ~/.pi/agent have the same gap; nothing records the
    outcome. Install-Pi makes one file symlink (banned-ai-terms.txt, setup.ps1 ~1315) with no cleanup.
    Suggested fix: record the outcome in the commit message; no code change is required by the
    acceptance criteria.
