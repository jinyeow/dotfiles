Tests lens (sonnet): 3 LOW, none blocking.
T1 tests/agent-skills.Tests.ps1:~570-580 only missing-description error path tested; no-frontmatter, no-name and missing-markers throws untested. introduced.
T2 :~534-545 fixtures never use codex/skills or pi/skills roots, or assert the missing-root continue branch. introduced.
T3 :591-597 drift test compares whole file; failure gives no row-level hint. nit. introduced.
