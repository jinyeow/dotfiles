C5 CONFIRMED LOW none introduced: merge test does not assert the hooks.json backup.
C6 PARTIAL LOW none/spec-at-most: two It blocks for four copied files; "case per file" ambiguous.
C7 CONFIRMED LOW-lik MED-impact none: own-hook list duplicated in setup.sh jq filter and setup.ps1 (1690,1717,1743); a new hook would be duplicated on re-run by setup.sh.
C8 PARTIAL LOW none: trust gate (92-95), AI-reference hard-block (98-130), project-brain SessionStart (135+) name only setup.ps1; Git guardrails section mostly covered (line 78).
C9 CONFIRMED LOW none: install step 1 (270-272) omits guardrail scripts, data files, hooks.json merge, jq.
