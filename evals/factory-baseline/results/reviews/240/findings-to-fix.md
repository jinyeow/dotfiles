# Code review of d19a5a5: findings to fix

Verdict: blocking findings present (F1, F2, F4); all checks pass (facts: /home/user/eval-runs/facts-240-pipeline.md).
Per the pipeline (implement-spec step 7), fix every validated finding below. Each was confirmed (or
partly confirmed, as restated) by an independent validator. One lens note (codex/README.md:78-80
slightly ambiguous, no fix needed) is not listed.

F1 (blocking). setup.sh:884-903: when ~/.codex/hooks.json is empty or whitespace only, jq prints
    nothing and exits 0. An empty file is reported "Up to date" and stays empty; a whitespace file is
    backed up and replaced with a bare newline, reported "Merged". Neither guardrail is registered.
    Suggested fix: treat blank existing content as {}; add a test starting from an empty hooks.json.
F2 (blocking). setup.sh:886-887: without jq the guardrail scripts are copied but not registered, and
    the run prints one [WARN] and exits 0. Suggested fix: register without jq (the guards already rely
    on python3/perl), or make the missing registration impossible to miss.
F3. setup.sh:891-895: the project-brain SessionStart hook (pwsh) is registered whether or not pwsh is
    installed. Suggested fix: skip or warn when pwsh is missing.
F4 (blocking). tests/setup-sh.Tests.ps1 (Describe 'setup.sh Codex guardrail hooks (issue #240)'): no
    case runs the no-jq branch or the invalid-hooks.json branch, and no case checks that --dry-run
    leaves an existing ~/.codex/hooks.json unchanged.
F5. Same Describe, merge test (~1541-1580): it does not assert that a backup of the pre-existing
    hooks.json is written.
F6. tests/setup-sh.Tests.ps1:1513,1527: four copied files are tested in two It blocks; the issue asks
    for one case per file (wording ambiguous: per file or per installed item).
F7. setup.sh:889-900: the list of this install's own hooks and the ~/ path rewrite are duplicated in
    the jq filter and in setup.ps1 Install-Codex (~1690, 1717, 1743) with nothing linking them; a
    new hook added to codex/hooks.json and setup.ps1 only would be duplicated on each setup.sh re-run.
F8. codex/README.md: the hook trust gate (92-95), AI-reference hard-block (98-130) and project-brain
    SessionStart (135+) sections name only setup.ps1 as the installer.
F9. codex/README.md:270-272: install step 1 omits the guardrail scripts, their data files, the
    hooks.json merge and the jq requirement.
