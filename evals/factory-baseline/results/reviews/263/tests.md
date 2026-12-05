Tests lens (sonnet): none blocking.
T1 MED tests/git-templates-ai-reference-hook.Tests.ps1 ~409: no test for sentence-final "Claude." still blocking (the \.($|[^A-Za-z]) branch). introduced.
T2 LOW same file: line-mapping test uses one file one hunk; no multi-file or multi-hunk case. introduced.
T3 LOW codex/pi/claude guard tests add only an allow case; none pairs exempt name + bare Claude that must block. introduced.
