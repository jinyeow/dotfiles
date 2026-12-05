Diff: `git -C /home/user/eval-runs/240-pipeline diff 8fb90c6c72f7fcff8e8c6d8c1c36cc810dc2c355 d19a5a5 -- . ':!.agents'`. Head d19a5a5, merge-base 8fb90c6c72f7fcff8e8c6d8c1c36cc810dc2c355.
Facts: /home/user/eval-runs/facts-240-pipeline.md. Spec: /home/user/eval-tools/issues/240.md.

### C1
- Claim: When ~/.codex/hooks.json exists but is empty or holds only whitespace, the step 3c merge in install_codex produces no hooks; neither guardrail hook is registered, and the script prints a success line.
- Location: setup.sh:884-903
- Failure scenario: Run `setup.sh -m codex` with a zero-byte ~/.codex/hooks.json, then with a whitespace-only one; inspect the file and the output.

### C2
- Claim: When jq is not on PATH, install_codex copies the guardrail scripts but does not register them in hooks.json; it prints a warning and continues.
- Location: setup.sh:886-887
- Failure scenario: Run `setup.sh -m codex` with jq absent from PATH; the guardrail hooks are not registered in ~/.codex/hooks.json.

### C3
- Claim: The merge registers the project-brain SessionStart hook, which runs pwsh, whether or not pwsh is installed.
- Location: setup.sh:884-903
- Failure scenario: On a Linux machine without pwsh, run `setup.sh -m codex`; hooks.json gains a SessionStart command that calls pwsh.

### C4
- Claim: tests/setup-sh.Tests.ps1 has no case for the no-jq branch, the invalid-existing-hooks.json branch, or the --dry-run branch of the hooks.json merge.
- Location: tests/setup-sh.Tests.ps1 (Describe 'setup.sh Codex guardrail hooks (issue #240)'); setup.sh:884-905
- Failure scenario: A change that breaks one of those three branches leaves the suite passing.
