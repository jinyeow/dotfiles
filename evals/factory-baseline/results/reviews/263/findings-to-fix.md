# Code review of 2aa0507: findings to fix

Verdict: blocking findings present (F1, F2); all checks pass (facts: /home/user/eval-runs/facts-263-pipeline.md).
Per the pipeline (implement-spec step 7), fix every issue the review raised, listed below. Each was
confirmed (or partly confirmed, as restated) by an independent validator. One raised claim is not
listed: a claude/ directory named without a leading dot still blocks, which is what the spec asks.

Introduced
F1 (blocking). ai-agents/_shared/banned-ai-terms.txt:28: the new Claude pattern lets through any
    Claude followed by a dot and a letter, so `https://claude.ai/code/session_01Abc`,
    `see claude.ai for the chat` and `https://claude.com/product` pass the hooks and all guards; at
    the merge-base they blocked. Suggested fix: block the product domains explicitly (for example a
    `\bclaude\.(ai|com)\b` line) or narrow the after-dot exemption; add hook and guard test cases.
F2 (blocking, spec). git/templates/hooks/pre-commit:103: a file name git quotes in the diff header
    (non-ASCII, `"` or `\` under core.quotepath=true) is printed as the raw header, for example
    `+++ "b/caf\303\251.md":3:`, not the file name.
F3. tests/git-templates-ai-reference-hook.Tests.ps1 (~409): no test that a sentence-final
    `Claude.` still blocks (the `\.($|[^A-Za-z])` branch).
F4. Same file (~422-430): the file:line test stages one file with one hunk; no case with two files
    or two hunks.
F5. tests/codex-ai-reference-guard.Tests.ps1, tests/pi-ai-reference-guard.Tests.ps1,
    tests/no-claude-session-trailer.Tests.ps1: only an allow case was added; none asserts that a
    message with an exempt name and a bare Claude still blocks.
F6. Stale comments that call the wordlist `\b`-bounded or name `\bClaude\b`:
    ai-agents/_shared/banned-ai-terms.txt:3, pi/extensions/ai-reference-guard.ts:23,
    tests/no-claude-session-trailer.Tests.ps1:249, codex/ai-reference-guard.sh:274.
F7. git/README.md (new paragraph after the `git config work.aiReferenceScan false` block) says the
    exemption covers "a name with a file extension"; the pattern also exempts Claude.ai, Claude.Foo
    and Claude.md.bak.
F8. pi/README.md:59: the edit joined a wrapped sentence into one 171-character line.
F9. Two revised lines keep an em-dash, which the writing rule forbids on lines you revise:
    git/README.md ("Scoped to work repos only" line) and git/templates/hooks/pre-commit
    ("match nothing. Any wordlist that yields zero usable patterns" line).

Pre-existing (reported separately; never blocking)
P1. git/templates/hooks/pre-commit:108 and commit-msg:143: a grep error (exit 2, for example an
    invalid pattern in the wordlist) is treated as no match, so the scan fails open although the
    hook's own comment says an installed-but-broken scan fails closed.
