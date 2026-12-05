Diff: `git -C /home/user/eval-runs/44-pipeline diff 9d237784d4d62edae764fcf86afb87564143df08 f69a3d3 -- . ':!.agents'`. Head f69a3d3, merge-base 9d237784d4d62edae764fcf86afb87564143df08.
Facts: /home/user/eval-runs/facts-44-pipeline.md. Spec: /home/user/eval-tools/issues/44.md.

### C1
- Claim: Invoke-Hook discards the sh hook's output and exit code, so if the resolved bash starts but cannot run the hook (BOM before the shebang, missing file, path translation failure), the five absence-assertion sh cases still pass.
- Location: tests/prepare-commit-msg.Tests.ps1:62-66
- Failure scenario: Point $script:HookSh at a file bash cannot execute; the five "trailer is absent" sh cases pass.

### C2
- Claim: The header of tests/Resolve-TestBash.ps1 says the helper "has zero consumers until #42-#45 land", while several suites (and now this one) dot-source it.
- Location: tests/Resolve-TestBash.ps1:6-7
- Failure scenario: A reader trusts the comment and treats the helper as unused.

### C3
- Claim: The new throw message in Invoke-Hook uses "; install Git for Windows" where the sibling suites' messages use a dash before "install Git for Windows".
- Location: tests/prepare-commit-msg.Tests.ps1:64; tests/ctags-hook.Tests.ps1:15; tests/setup-sh.Tests.ps1:12
- Failure scenario: Inconsistent wording across suites for the same condition.

### C4
- Claim: The header comment of tests/prepare-commit-msg.Tests.ps1 does not say that the sh variant now needs a real (non-WSL-launcher) bash.
- Location: tests/prepare-commit-msg.Tests.ps1:1-12
- Failure scenario: A reader of the header does not learn why sh cases throw on a machine without Git bash.
