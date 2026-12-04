Diff: `git -C /home/user/eval-runs/239-pipeline diff 18ae25e6bde0382871887d6796d0c74fa9eba5c2 a8a8306 -- . ':!.agents'`. Head a8a8306, merge-base 18ae25e6bde0382871887d6796d0c74fa9eba5c2.
Facts: /home/user/eval-runs/facts-239-pipeline.md. Spec: /home/user/eval-tools/issues/239.md.

### C9
- Claim: The README prose added by this change lists by hand the 25 skills vendored from mattpocock/skills and the other upstream sources; nothing tests that list.
- Location: README.md:115
- Failure scenario: A vendored skill is added or renamed; the prose list goes stale and no test fails.

### C10
- Claim: The table header keeps the word "Source", but the column now holds the source root (ai-agents/skills/, claude/skills/), where it used to hold the upstream provenance.
- Location: README.md:120; .github/scripts/Update-ReadmeSkillTable.ps1:88
- Failure scenario: A reader looks in the Source column for the upstream repository and finds a local folder.

### C11
- Claim: ai-agents/README.md (from about line 102) and the pointer in claude/README.md:215 hold a second hand-maintained skill roster that nothing generates or tests.
- Location: ai-agents/README.md:~102; claude/README.md:215
- Failure scenario: A skill is added; the root README table updates and the ai-agents/README.md roster goes stale.
