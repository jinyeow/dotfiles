Diff: `git -C /home/user/eval-runs/263-pipeline diff caf800380c4a05e0fd40320089642f617970666e 2aa0507 -- . ':!.agents'`. Head 2aa0507, merge-base caf800380c4a05e0fd40320089642f617970666e.
Facts: /home/user/eval-runs/facts-263-pipeline.md. Spec: /home/user/eval-tools/issues/263.md.

### C5
- Claim: No test checks that a sentence-final `Claude.` (a dot followed by end of line or a non-letter) still blocks.
- Location: tests/git-templates-ai-reference-hook.Tests.ps1 (new cases, about line 409); ai-agents/_shared/banned-ai-terms.txt:28
- Failure scenario: Replace the pattern with `(^|[^.A-Za-z0-9_])Claude($|[^.A-Za-z0-9_])`; the suite still passes while `written by Claude.` no longer blocks.

### C6
- Claim: The test of the block message's file:line output stages one file with one hunk; no test stages two files or two separate hunks.
- Location: tests/git-templates-ai-reference-hook.Tests.ps1 ("prints each matching added line" test)
- Failure scenario: A change that stops resetting the file name or line number between files or hunks leaves the suite passing.

### C7
- Claim: The Codex, Pi and Claude guard tests add only an allow case for exempt names; none asserts that a message with an exempt name and a bare Claude still blocks.
- Location: tests/codex-ai-reference-guard.Tests.ps1, tests/pi-ai-reference-guard.Tests.ps1, tests/no-claude-session-trailer.Tests.ps1 (added cases)
- Failure scenario: A guard that skips scanning any message containing CLAUDE.md passes these tests.

### C8
- Claim: Comments still describe the wordlist as `\b`-bounded or name the Claude pattern as `\bClaude\b`, which the changed Claude line no longer is.
- Location: ai-agents/_shared/banned-ai-terms.txt:3; pi/extensions/ai-reference-guard.ts:23; tests/no-claude-session-trailer.Tests.ps1:249; codex/ai-reference-guard.sh:274
- Failure scenario: A reader of those comments expects every pattern to be `\b`-bounded.
