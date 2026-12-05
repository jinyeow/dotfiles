Bugs lens (sonnet): no blocking.
B1 LOW(MED lik) banned-ai-terms.txt Claude line: also exempts claude.ai, claude.com, code.claude.com URLs; "see https://claude.ai/code/session_x" now passes hook and guards, blocked before. introduced.
B2 LOW pre-commit awk sub(/^\+\+\+ b\//): quoted non-ASCII path header not stripped; message prints +++ "b/...". cosmetic. introduced.
B3 LOW(MED impact) pre-commit grep -Ein exit 2 treated as no match -> fails open. pre-existing (line rewritten).
