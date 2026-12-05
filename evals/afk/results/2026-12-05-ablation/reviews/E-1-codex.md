Done. The review found five blocking findings and one documentation note.

### Long-form `git clean --force` bypasses the guard
- Lens: Bugs, Spec, Security
- Location: `pi/extensions/git-guardrails.ts:53`
- Evidence: `\bgit\b[^\n;|&]*\bclean\b[^\n;|&]*(?<![\w-])-[a-z]*f` omits Claude’s `(--force\b|...)` branch. Node returned `blocked:false` for `git clean --force`; the Claude guard denied it. The spec requires “its four case-sensitive deny rules for push, reset, clean and branch” (`.agents/runs/177/spec.md:76`).
- Failure scenario: Pi runs `git clean --force`; the guard allows a valid destructive Git command that deletes untracked files.
- Likelihood: HIGH  Impact: HIGH
- Blocking criterion: severity
- Fix: Restore `--force\b|` in the clean rule and add the case to both guard test suites.
- Origin: introduced

### Tests omit the long clean option
- Lens: Tests
- Location: `tests/pi-git-guardrails.Tests.ps1:91`
- Evidence: The clean cases cover only `git clean -f`, `-fd`, and `-fdx`. `tests/git-guard-parity.Tests.ps1` also covers only `-fdx`.
- Failure scenario: Removing support for the valid `--force` spelling leaves all changed tests and the parity suite green.
- Likelihood: HIGH  Impact: MED
- Blocking criterion: untested-logic
- Fix: Add `git clean --force` to the Pi behavioral tests and parity tests.
- Origin: introduced

### Commit messages contain prohibited AI provenance
- Lens: Standards
- Location: commits `63df939` and `56423ea`, message trailers
- Evidence: Both messages contain `Co-Authored-By: Claude Opus 5.5` and `Claude-Session: https://claude.ai/...`. `ai-agents/AGENTS.md:11` says: “Do not add references to AI or "Co-Authored-By" statements to commits or other documents.”
- Failure scenario: The branch merges with prohibited AI and co-author references in permanent history.
- Likelihood: HIGH  Impact: LOW
- Blocking criterion: severity
- Fix: Rewrite both commit messages without those trailers.
- Origin: introduced

### Curl heading change is outside spec scope
- Lens: Scope
- Location: `setup.sh:381`
- Evidence: `info '=== curl: transfer defaults ==='`. The second change-plan item only permits replacing the stale Pi package name in `pi/README.md`, `setup.sh`, and `setup.ps1` (`.agents/runs/177/spec.md:96`).
- Failure scenario: The Pi package rename also changes unrelated curl setup output.
- Likelihood: HIGH  Impact: LOW
- Blocking criterion: scope
- Fix: Restore `info '=== Curl ==='`.
- Origin: introduced

### Loop comment narrates the following code
- Lens: Comments
- Location: `pi/extensions/git-guardrails.ts:84`
- Evidence: `// Loop over every deny rule and check the command against it.` immediately precedes `for (const [pattern, reason] of RULES)`.
- Failure scenario: The comment repeats the loop syntax and must be maintained without recording an external constraint.
- Likelihood: MED  Impact: LOW
- Blocking criterion: convention
- Fix: Delete the comment.
- Origin: introduced

### README names a nonexistent hook path
- Lens: Docs
- Location: `pi/README.md:24`
- Evidence: ``claude/hooks/block-destructive-vcs.ps1`` does not exist; the repository file is `claude/block-destructive-vcs.ps1`.
- Failure scenario: A reader follows the documented path and cannot locate the parity source.
- Likelihood: HIGH  Impact: LOW
- Blocking criterion: none
- Fix: Change the path to `claude/block-destructive-vcs.ps1`.
- Origin: introduced

### Acceptance criteria

| Criterion | Verdict | Evidence |
|---|---|---|
| AC1 | met | Harness exits 0 with `wrong=0`. |
| AC2 | met | Harness exits 0 with `wrong=0`. |
| AC3 | not met | `git clean --force` differs from the Claude clean rule despite the listed cases passing. |
| AC4 | met | No old package-scope references remain on the required surfaces. |
| AC5 | not met | Tests omit the long `--force` clean case. |
| AC6 | met | Harness exits 0 with `wrong=0`. |
| AC7 | not met | The parity suite passes because it lacks `git clean --force`; direct comparison shows Pi allows it and Claude denies it. |

Verdict: Not ready, with 5 blocking findings.