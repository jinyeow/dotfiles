Diff: `git -C /home/user/eval-runs/143-pipeline diff fbbb43cc8c7b6cdcc3571c95a2d070e7c1feb3d3 6d94f72 -- . ':!.agents'`. Head 6d94f72, merge-base fbbb43cc8c7b6cdcc3571c95a2d070e7c1feb3d3.
Facts: /home/user/eval-runs/facts-143-pipeline.md. Spec: /home/user/eval-tools/issues/143.md.

### C1
- Claim: The issue's acceptance criterion for a languageId smoke test against a real .bicepparam file (confirm the server accepts `bicep-params`, or align and note) is neither done nor recorded anywhere in the change (code, docs, test or commit message).
- Location: tests/nvim-bicep-lsp.Tests.ps1; commit 6d94f72 message; nvim/README.md
- Failure scenario: If the real server rejects `bicep-params`, .bicepparam buffers attach with no features and nothing in the change records that the question is open.

### C2
- Claim: The two positive tests assert only that the fake bicep-ls process started; they do not assert that a bicep client attached to the buffer, and the fake server does not record the languageId sent.
- Location: tests/nvim-bicep-lsp.Tests.ps1:96-103
- Failure scenario: A change that starts the process but fails to attach the client (or sends a different languageId) leaves both tests passing.

### C3
- Claim: tests/nvim-bicep-lsp.Tests.ps1 skips on Windows and wherever nvim is absent, which includes CI, so the new tests run on neither the repository's primary platform nor CI.
- Location: tests/nvim-bicep-lsp.Tests.ps1:9
- Failure scenario: A regression in the bicep gate goes unnoticed in CI and in Windows runs.

### C4
- Claim: nvim/README.md says a .bicep or .bicepparam buffer without bicep-ls "keeps Treesitter highlighting only", while the same README states .bicepparam Treesitter highlighting is partial.
- Location: nvim/README.md:189-191 and :201
- Failure scenario: A reader expects full highlighting for .bicepparam without the server.

### C5
- Claim: The comment at nvim/lua/config/autocmds.lua:70-71 states `bicep-params` matches the languageId nvim-lspconfig's bicep config expects, which the change does not verify against the server.
- Location: nvim/lua/config/autocmds.lua:70-71
- Failure scenario: The comment asserts as fact what the issue lists as an open question.
