# Code review of 6d94f72: findings to fix

Verdict: blocking finding present (F1); all checks pass (facts: /home/user/eval-runs/facts-143-pipeline.md).
Per the pipeline (implement-spec step 7), fix every validated finding below. Each was confirmed (or
partly confirmed, as restated) by an independent validator. Not listed: the autocmds.lua:70 languageId
comment (pre-existing, covered by F1), and lens notes that needed no fix (a possibly redundant
filetypes pin, a 2 s wait in the absent-server test, absence-only checks in that test).

F1 (blocking, spec). Acceptance criterion 3 (languageId smoke test against a real .bicepparam file:
    confirm the server accepts `bicep-params`, or align on the accepted id and note it) is neither done
    nor recorded: the only .bicepparam test uses a fake bicep-ls shim, and the commit message and
    nvim/README.md say nothing about the check. Suggested fix: run it against the real server if one is
    available; if not, record in the change (commit message, README or spec) that the check is still
    open and what to do if the id is rejected.
F2. tests/nvim-bicep-lsp.Tests.ps1:90-103: both positive tests assert only that the fake process
    started; neither asserts a bicep client attached, and the shim records no languageId. Suggested fix:
    assert `Clients` is 1 in the positive cases; optionally have the shim log the didOpen languageId and
    assert `bicep-params` for the .bicepparam case.
F3. tests/nvim-bicep-lsp.Tests.ps1:9,75: the suite skips on Windows (POSIX shell shim) and in CI (no
    Neovim installed), so it does not run on the repository's primary platform. Suggested fix: a
    Windows shim (.cmd or .ps1) so the Windows skip can go, or state the gap where the test is listed.
F4. nvim/README.md:189-191: the new sentence says a buffer without bicep-ls "keeps Treesitter
    highlighting only" without repeating or linking the partial-highlighting caveat for .bicepparam
    at :201. Suggested fix: say it is partial for .bicepparam or point to the paragraph below.
