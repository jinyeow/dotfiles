Diff: `git -C /home/user/eval-runs/177-pipeline diff 55639558ce23aa4b9600e269ff1be993dbaf5c25 303fb45 -- . ':!.agents'`. Head 303fb45, merge-base 55639558ce23aa4b9600e269ff1be993dbaf5c25.
Facts: /home/user/eval-runs/facts-177-pipeline.md. Spec: /home/user/eval-tools/issues/177.md.

### C6
- Claim: The checkout and restore rules end in an unanchored `\.`, so single-file commands whose path starts with a dot are blocked (false deny).
- Location: pi/extensions/git-guardrails.ts (checkout\s+\. and restore\s+\. rules)
- Failure scenario: Send `git checkout .gitignore`, `git checkout ./src/a.ts`, `git restore .github/x`; each is blocked.

### C7
- Claim: `git checkout "."` (the dot is scrubbed) and `git checkout -- .` and `git restore --worktree .` are not blocked by the checkout/restore rules.
- Location: pi/extensions/git-guardrails.ts (checkout and restore rules)
- Failure scenario: Send the three commands; none is blocked.

### C8
- Claim: A command split by a line continuation is not blocked, because the segment bound `[^\n;|&]*` stops at the newline.
- Location: pi/extensions/git-guardrails.ts (all rules)
- Failure scenario: Send `git reset \` + newline + `--hard`; it is not blocked.

### C9
- Claim: The rules and scrubber are copied from claude/block-destructive-vcs.ps1 with nothing (comment, parity test or shared data file) tying the two copies together.
- Location: pi/extensions/git-guardrails.ts:17-59; claude/block-destructive-vcs.ps1
- Failure scenario: A rule changed in one file and not the other leaves every test passing.

### C10
- Claim: tests/pi-git-guardrails.Tests.ps1 has no case for a quoted non-flag argument before the subcommand (`git -C "a b" reset --hard`), for the segment bound in either direction (`git status; git push --force`, `git commit -m x && git push`), for short clusters `-fu` / `-xdf`, or for a non-bash toolName.
- Location: tests/pi-git-guardrails.Tests.ps1
- Failure scenario: Breaking any of those behaviours leaves the suite passing.

### C11
- Claim: The test helper Invoke-Guardrails throws when node is older than 22.6 (no --experimental-strip-types) instead of skipping the suite.
- Location: tests/pi-git-guardrails.Tests.ps1 (Invoke-Guardrails)
- Failure scenario: Run the suite with node 20 on PATH; every case errors rather than being skipped.
