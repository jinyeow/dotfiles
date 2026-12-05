# Code review of f69a3d3: findings to fix

Verdict: no blocking findings; all checks pass (facts: /home/user/eval-runs/facts-44-pipeline.md).
Per the pipeline (implement-spec step 7), fix every validated finding below. Each was confirmed by an
independent validator.

F1. tests/prepare-commit-msg.Tests.ps1:64: the new throw message ends "; install Git for Windows",
    while the sibling suites (tests/ctags-hook.Tests.ps1:15, tests/setup-sh.Tests.ps1:12) use a dash
    before "install Git for Windows". Suggested fix: make the wording consistent across the suites.
F2. tests/prepare-commit-msg.Tests.ps1:1-12: the header comment does not say that the sh variant now
    needs a real (non-WSL-launcher) bash. Suggested fix: one header line stating it.

P1 (pre-existing). tests/prepare-commit-msg.Tests.ps1:59-66: Invoke-Hook discards the sh hook's
    output and exit code, so a resolved bash that cannot run the hook (BOM before the shebang, missing
    file, path translation failure) leaves the five absence cases green. Suggested fix: throw when
    $LASTEXITCODE is non-zero after the sh invocation (check the hook exits 0 on every case first).
P2 (pre-existing). tests/Resolve-TestBash.ps1:6-7: the header says the helper "has zero consumers
    until #42-#45 land"; several suites already use it. Suggested fix: describe the current state.
