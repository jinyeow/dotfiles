Diff: `git -C /home/user/eval-runs/240-pipeline diff 8fb90c6c72f7fcff8e8c6d8c1c36cc810dc2c355 d19a5a5 -- . ':!.agents'`. Head d19a5a5, merge-base 8fb90c6c72f7fcff8e8c6d8c1c36cc810dc2c355.
Facts: /home/user/eval-runs/facts-240-pipeline.md. Spec: /home/user/eval-tools/issues/240.md.

### C5
- Claim: The hooks.json merge test does not assert that a backup of a pre-existing hooks.json is written.
- Location: tests/setup-sh.Tests.ps1 (merge test, about line 1535)
- Failure scenario: Remove the backup call from the merge; the suite still passes.

### C6
- Claim: The four copied files (two hook scripts and their two data files) are tested in two It blocks, while the issue asks for one tests/setup-sh.Tests.ps1 case per file.
- Location: tests/setup-sh.Tests.ps1:1519, 1531
- Failure scenario: Reading the test list shows two copy cases for four files.

### C7
- Claim: The list of this install's own hook scripts and the ~/ path rewrite are defined both in setup.ps1 Install-Codex and in the jq filter in setup.sh, with nothing linking the two.
- Location: setup.sh:889-900
- Failure scenario: A new Codex hook is added to codex/hooks.json and setup.ps1 only; setup.sh treats it as foreign and keeps stale copies of it.

### C8
- Claim: After this change, codex/README.md still names only setup.ps1 as the installer in the Git guardrails, hook trust gate, AI-reference hard-block and project-brain SessionStart sections.
- Location: codex/README.md:55, 59, 94, 100, 124, 137
- Failure scenario: A Linux reader of those sections concludes setup.sh does not install those hooks.

### C9
- Claim: codex/README.md install step 1 does not mention the guardrail scripts, their data files, the hooks.json merge or the jq requirement.
- Location: codex/README.md:270-272
- Failure scenario: A reader following the install steps does not learn that jq is needed for the hooks to be registered.
