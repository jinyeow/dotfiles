# Code review of a8a8306: findings to fix

Verdict: no blocking finding. Checks: all pass except pssa, whose one gated result
(winget/packages.ps1:54, PSUseCmdletCorrectly) is in a file this change does not touch
(facts: /home/user/eval-runs/facts-239-pipeline.md).
Per the pipeline (implement-spec step 7), fix every issue the review raised, listed below. Each was
confirmed (or partly confirmed, as restated) by an independent validator.

Introduced
F1. .github/scripts/Update-ReadmeSkillTable.ps1:43, :76, :101 and tests/agent-skills.Tests.ps1:583-589:
    only the missing-description throw is tested; the missing-name, no-frontmatter and
    README-without-markers throws have no test.
F2. tests/agent-skills.Tests.ps1:535-565: no fixture uses codex/skills or pi/skills, and no test
    covers a missing source root (the `continue` at script :66-69).
F3. tests/agent-skills.Tests.ps1:591-599: the committed-table test compares two whole-file strings,
    so a failure does not point at the differing row.
F4. Update-ReadmeSkillTable.ps1:40-50: `description:` with no value, or `description: >` with no
    folded lines, gives an empty Description cell and exit 0 (repro: row `| `a` | `ai-agents/skills/` |  |`).
F5. Update-ReadmeSkillTable.ps1:24: the source-root list is a literal also kept in
    tests/agent-skills.Tests.ps1:8-12, setup.ps1 and setup.sh, with nothing linking them; a fifth root
    would be left out of the table with no failing test.
F6. Update-ReadmeSkillTable.ps1:62-85: no duplicate-name guard, and the sort compares names only.
    Directory-name collisions are caught by an existing test; a frontmatter name that differs from
    its directory is not.
F7. Update-ReadmeSkillTable.ps1 sits in .github/scripts/ beside the CI helper, but CI does not call it;
    it is run by hand and reached only through Pester.
F8. Update-ReadmeSkillTable.ps1:40: $Key is interpolated into the regex without [regex]::Escape.
F9. README.md:115: the 25 vendored mattpocock/skills names and other upstream sources are kept by
    hand in prose; nothing tests them.
F10. README.md:120 and script :88: the header still says "Source" while the column now holds the
    source root, where it used to hold the upstream provenance.

Pre-existing (reported separately; never blocking)
P1. ai-agents/README.md:47-103 holds a hand-written 57-skill roster (claude/README.md:215 points to it)
    that nothing generates or tests.
