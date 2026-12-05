Done: read-only review found five blocking findings and one documentation note.

### 1. [Bugs; Security, Spec] `git clean --force` bypasses the guard

- Location: `pi/extensions/git-guardrails.ts:54`
- Evidence:
  > `/\bgit\b[^\n;|&]*\bclean\b[^\n;|&]*(?<![\w-])-[a-z]*f/`

  Claude’s source rule includes:
  > `(--force\b|(?<![\w-])-[a-z]*f)`

  Direct execution returned `blocked:false` for Pi, while Claude returned `permissionDecision:"deny"`.
- Failure scenario: Pi runs `git clean --force`; the handler permits it and Git can delete untracked files without a prompt.
- Likelihood: HIGH; Impact: HIGH
- Blocking criterion: severity
- Suggested minimal fix: restore the `--force\b|` alternative and add `git clean --force` plus quoted `"--force"` cases to the Pi tests.
- Origin: introduced

### 2. [Spec; Bugs] JavaScript word boundaries break Claude parity

- Location: `pi/extensions/git-guardrails.ts:42`
- Evidence:
  > `JavaScript \b and \w are ASCII-only where .NET's are Unicode-aware`
  >
  > `/\bgit\b.../`

  Direct execution of `égit push --force` was blocked by Pi and allowed by Claude. The spec permits only the one-pass quote-scrub difference and requires the guards to decide alike ([spec.md:15](/home/user/eval-runs/abl-E-2/.agents/runs/177/spec.md:15)).
- Failure scenario: a command whose executable name contains `git` next to a Unicode word character receives a false destructive-command denial in Pi.
- Likelihood: LOW; Impact: MED
- Blocking criterion: spec
- Suggested minimal fix: replace JavaScript `\b`/`\w` assumptions with Unicode-aware boundaries matching .NET semantics, then add the reproduced case to the Pi tests.
- Origin: introduced

### 3. [Scope] The curl heading change does not trace to issue 177

- Location: `setup.sh:381`
- Evidence:
  > `info '=== curl: transfer defaults ==='`

  The spec limits setup changes to replacing the Pi package name ([spec.md:95](/home/user/eval-runs/abl-E-2/.agents/runs/177/spec.md:95)).
- Failure scenario: any setup run containing the curl module now emits unrelated changed output, widening the package-name commit beyond its objective.
- Likelihood: HIGH; Impact: LOW
- Blocking criterion: scope
- Suggested minimal fix: restore `info '=== Curl ==='`.
- Origin: introduced

### 4. [Standards] Both commits contain prohibited AI provenance

- Location: `63df939:commit-message`; `56423ea:commit-message`
- Evidence:
  > `Co-Authored-By: Claude Opus 5.5 ...`
  >
  > `Claude-Session: https://claude.ai/...`

  This violates [ai-agents/AGENTS.md:11](/home/user/eval-runs/abl-E-2/ai-agents/AGENTS.md:11):
  > `Do not add references to AI or "Co-Authored-By" statements to commits`
- Failure scenario: merging these commits preserves prohibited provenance in repository history.
- Likelihood: HIGH; Impact: LOW
- Blocking criterion: convention
- Suggested minimal fix: rewrite both commit messages without the two provenance trailers.
- Origin: introduced

### 5. [Comments] The loop comment only narrates the next line

- Location: `pi/extensions/git-guardrails.ts:84`
- Evidence:
  > `// Loop over every deny rule and check the command against it.`
  >
  > `for (const [pattern, reason] of RULES) {`

  This violates gate K in `.claude/skills/_shared/review-rubric.md:50`.
- Failure scenario: the comment duplicates self-explanatory code and can become stale when the loop changes.
- Likelihood: HIGH; Impact: LOW
- Blocking criterion: convention
- Suggested minimal fix: delete the comment.
- Origin: introduced

### 6. [Docs] README points to a nonexistent hook path

- Location: `pi/README.md:24`
- Evidence:
  > ``claude/hooks/block-destructive-vcs.ps1``

  That path does not exist. The hook is `claude/block-destructive-vcs.ps1`.
- Failure scenario: a reader follows the documented source path and cannot find the referenced guard.
- Likelihood: LOW; Impact: LOW
- Blocking criterion: none
- Suggested minimal fix: replace the path with `claude/block-destructive-vcs.ps1`.
- Origin: introduced

### Acceptance criteria

| Criterion | Verdict | Evidence |
|---|---|---|
| AC1 | met | Supplied acceptance harness passes. |
| AC2 | met | Supplied acceptance harness passes. |
| AC3 | not met | The listed harness cases pass, but Claude’s `git clean --force` deny case is missing from Pi. |
| AC4 | met | The old package scope is absent from all three named files. |
| AC5 | not met | Tests run the real handler, but lines 87–98 omit the long `git clean --force` form, allowing finding 1 through. |
| AC6 | met | The one-pass mixed-quote cases pass. |
| AC7 | not met | The current parity suite passes but omits both reproduced disagreements above. |

The remaining decisions and non-goals are satisfied: Claude and the parity test were unchanged, the one-pass scrub exists, Pi-only checkout/restore denies remain, deny reasons are rule-specific, the package name is current, and tests invoke the real handler.

No independent Tests-lens finding: the missing coverage belongs to the confirmed guard bug under the charter. No other Standards, Scope, Security, or Docs findings.

Not ready: 5 blocking findings.