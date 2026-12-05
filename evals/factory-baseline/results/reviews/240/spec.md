Spec lens (sonnet): no blocking. All requirements met (AGENTS.d pre-existing in base).
S1 LOW tests/setup-sh.Tests.ps1:1519,1531: four copied files share two It blocks (issue says one case per file). introduced.
S2 LOW setup.sh:886-887: without jq the merge is skipped with a warning; guardrails copied but not registered; no test of the no-jq branch. introduced, design choice.
