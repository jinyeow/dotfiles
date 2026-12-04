# Code review of 303fb45: findings to fix

Verdict: blocking findings present (F1, F2, F3, F4); all checks pass (facts: /home/user/eval-runs/facts-177-pipeline.md).
Per the pipeline (implement-spec step 7), fix every validated finding below. Each was confirmed (or
partly confirmed, as restated) by an independent validator, who ran the real handler at head and at
the merge-base. Not listed: allowing plain `git push` (validated as following the issue's instruction
to port the Claude hook's logic; a policy choice for the owner, not a defect), and lens notes that
needed no fix.

F1 (blocking). pi/extensions/git-guardrails.ts:52-60,68: scrubQuotes deletes the quoted argument of
    `bash -c`, `sh -c`, `eval` and `pwsh -c`, so `bash -c "git reset --hard"`, `sh -c 'git push --force'`,
    `eval "git clean -fdx"` are allowed; the merge-base blocked them. Suggested fix: when a quoted
    segment is the argument of a shell -c / -Command or eval, run the rules on its (scrubbed) inner
    text; add tests for these wrappers.
F2 (blocking). pi/extensions/git-guardrails.ts:59: the double-quote pass runs over the whole string
    before the single-quote pass, so quotes the shell never pairs are paired:
    `echo '"'; git reset --hard; echo '"'` is allowed. Suggested fix: one left-to-right pass with a
    single alternation (escape | double-quoted | single-quoted) so the first opening quote wins; add
    this case as a test.
F3 (blocking). pi/extensions/git-guardrails.ts:33: the clean rule's `-[a-z]*f` misses clusters with an
    uppercase letter before f: `git clean -Xdf`, `-dXf`, `-Xf` are allowed (the merge-base used
    `-[a-zA-Z]*f`). Suggested fix: `-[a-zA-Z]*f` in the clean rule (and push rule); add tests.
F4 (blocking). pi/extensions/git-guardrails.ts:25: remote-destructive pushes without -f/--force pass:
    `git push origin +main`, `git push --mirror`, `git push --delete origin main`, `git push -d origin main`,
    `git push origin :main`. Suggested fix: extend the push rule to `+refspec`, `:refspec`, --mirror,
    --delete/-d; add tests.
F5. pi/extensions/git-guardrails.ts (all rules): a command split with a line continuation
    (`git reset \` newline `--hard`) is allowed, because the segment bound stops at the newline; the
    merge-base blocked it. Suggested fix: join backslash-newline continuations before matching; add a test.
F6. pi/extensions/git-guardrails.ts and claude/block-destructive-vcs.ps1: the rules and scrubber are
    duplicated with only a one-way prose reference and no mechanical check. Suggested fix: a parity
    test (or a shared rules data file) so a change in one copy fails the suite.
F7. tests/pi-git-guardrails.Tests.ps1: no case for a quoted non-flag argument before the subcommand
    (`git -C "a b" reset --hard`), the segment bound in either direction (`git status; git push --force`
    blocks, `git commit -m x && git push` allows), short clusters `-fu` / `-xdf`, or a non-bash toolName.
F8. tests/pi-git-guardrails.Tests.ps1 (Invoke-Guardrails): on node older than 22.6 every case throws
    instead of the suite being skipped. Suggested fix: a version check that skips with a clear reason.

P1 (pre-existing). pi/extensions/git-guardrails.ts (checkout/restore rules): the trailing `\.` is
    unanchored, so `git checkout .gitignore`, `git checkout ./src/a.ts`, `git restore .github/x` are
    blocked (false deny). Suggested fix: `\.(?=\s|$|[;|&])`.
P2 (pre-existing, partly introduced). Same rules: `git checkout -- .`, `git restore --worktree .` and
    (newly, since the scrub deletes the quoted dot) `git checkout "."` are allowed. Suggested fix:
    allow an optional `--` and option words before the dot, and keep a quoted lone dot.
