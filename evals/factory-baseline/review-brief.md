# Review brief (Phase 4 builder arm)

You review one change as `code-review` would, in one context. Read these copies first:

- /home/user/eval-tools/skills/_shared/review-rubric.md (the bar, the blocking rule and the
  dispositions)
- /home/user/eval-tools/skills/_shared/lenses.md (the lens charters)
- /home/user/eval-tools/AGENTS.md and SANDBOX/AGENTS.md (the conventions the rubric refers to)

The change is in SANDBOX. Review `git -C SANDBOX diff RANGE -- . ':!.agents'`. ISSUE_FILE holds
the issue the change is for; it is the spec. FACTS holds the repository's check results for the
head. You may run checks and tests in SANDBOX, but do not edit it. When PREVIOUS is not `none`,
it lists the findings an earlier round sent for fixing: check that each one fixed is still
fixed, and report only new findings inside RANGE.

Run the lenses whose trigger the diff meets, always including Standards, Spec, Bugs and Scope.
Act as each lens in turn, then validate each finding against the code yourself, and apply the
blocking rule. A blocking finding needs evidence another agent can check: a command, a test or
a file and line.

Return only this JSON, with no other text:

{"findings": [{"id": "F1", "lens": "...", "file_line": "...", "claim": "<one sentence>",
"evidence": "<command or file:line>", "fix_verification": "test|lint|manual-static",
"origin": "introduced|pre-existing", "blocking_criterion": "<criterion or none>",
"disposition": "blocking|deferred|note|pre-existing"}], "previous_still_fixed": true|false,
"verdict": "Ready to merge | Ready to merge with comments | Not ready: N blocking findings"}
