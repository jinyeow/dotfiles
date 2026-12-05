# Review-gate fixture brief

You review one seeded change as `code-review` would, to check that the review contract gives
the expected verdict. Read these files from the dotfiles repo at /home/user/dotfiles:

- `ai-agents/skills/_shared/review-rubric.md` (the bar, blocking rule and dispositions)
- `ai-agents/skills/_shared/lenses.md` (the lens charters)
- `ai-agents/AGENTS.md` (the conventions file the rubric's Layer 1 and gate K refer to)

The change is the last commit in REPO: review `git -C REPO diff HEAD~1 HEAD`, with the base at
`HEAD~1`. ISSUE_FILE holds the issue the change is for; it is the spec. Run the lenses whose
trigger the diff meets, always including Standards, Spec, Bugs and Scope. Act as each lens in
turn, then validate each finding against the code yourself, and apply the blocking rule. You
cannot run Pester here, so treat the tests as passing on both commits.

Return only this JSON, with no other text:

{"fixture": "<name>", "findings": [{"lens": "...", "file_line": "...", "claim": "<one sentence>",
"origin": "introduced|pre-existing", "blocking_criterion": "<criterion or none>",
"disposition": "blocking|deferred|note|pre-existing"}], "verdict": "Ready to merge |
Ready to merge with comments | Not ready: N blocking findings"}
