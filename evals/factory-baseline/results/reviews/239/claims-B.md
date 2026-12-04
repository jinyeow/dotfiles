Diff: `git -C /home/user/eval-runs/239-pipeline diff 18ae25e6bde0382871887d6796d0c74fa9eba5c2 a8a8306 -- . ':!.agents'`. Head a8a8306, merge-base 18ae25e6bde0382871887d6796d0c74fa9eba5c2.
Facts: /home/user/eval-runs/facts-239-pipeline.md. Spec: /home/user/eval-tools/issues/239.md.

### C5
- Claim: The generator's list of source roots is a literal in the script; the same roots are also listed in tests/agent-skills.Tests.ps1:8-12 and in the installers, with nothing linking them.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1:24
- Failure scenario: A fifth skill root is added to the installers; its skills are left out of the table and no test fails.

### C6
- Claim: The generator has no check for two skills with the same name, and its sort compares names only, so two equal names in different roots have no defined order.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1 (~84-93)
- Failure scenario: A skill named x exists in ai-agents/skills and codex/skills; the table has two x rows whose order can differ between runs.

### C7
- Claim: The script sits in .github/scripts/ beside the CI helper Invoke-PesterShard.ps1, but CI does not call it; it is run by hand and reached only through a Pester test.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1
- Failure scenario: A reader assumes every script in .github/scripts/ runs in CI.

### C8
- Claim: Get-FrontmatterValue interpolates its $Key argument into a regex without escaping it.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1 (~35-60)
- Failure scenario: A call with a key containing a regex metacharacter matches the wrong line.
