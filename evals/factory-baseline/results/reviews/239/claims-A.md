Diff: `git -C /home/user/eval-runs/239-pipeline diff 18ae25e6bde0382871887d6796d0c74fa9eba5c2 a8a8306 -- . ':!.agents'`. Head a8a8306, merge-base 18ae25e6bde0382871887d6796d0c74fa9eba5c2.
Facts: /home/user/eval-runs/facts-239-pipeline.md. Spec: /home/user/eval-tools/issues/239.md.

### C1
- Claim: Of the generator's error branches, only the missing-description one has a test; the README-without-markers, SKILL.md-without-frontmatter and missing-name branches have none.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1 (throws near lines 74-79 and 93-96); tests/agent-skills.Tests.ps1 (~570-580)
- Failure scenario: A change that makes the generator rewrite a README with no markers, or skip a SKILL.md with no frontmatter, leaves the suite passing.

### C2
- Claim: No generator test fixture places a skill under codex/skills or pi/skills, or asserts what happens when a source root is missing.
- Location: tests/agent-skills.Tests.ps1 (~534-545); .github/scripts/Update-ReadmeSkillTable.ps1:24
- Failure scenario: A change that drops codex/skills from the scanned roots leaves the suite passing.

### C3
- Claim: The committed-table test compares the whole README text in one assertion, so a failure reports the whole file rather than the differing row.
- Location: tests/agent-skills.Tests.ps1:591-597
- Failure scenario: One row drifts; the failure message shows a whole-file mismatch.

### C4
- Claim: A SKILL.md whose frontmatter has `description:` with no value, or `description: >` with no folded lines, gives an empty Description cell and no error.
- Location: .github/scripts/Update-ReadmeSkillTable.ps1 (Get-FrontmatterValue, ~40-50)
- Failure scenario: Add a skill with `description:` and no value; the generator writes a row with an empty description and exits 0.
