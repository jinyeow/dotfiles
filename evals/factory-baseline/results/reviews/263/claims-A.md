Diff: `git -C /home/user/eval-runs/263-pipeline diff caf800380c4a05e0fd40320089642f617970666e 2aa0507 -- . ':!.agents'`. Head 2aa0507, merge-base caf800380c4a05e0fd40320089642f617970666e.
Facts: /home/user/eval-runs/facts-263-pipeline.md. Spec: /home/user/eval-tools/issues/263.md.

### C1
- Claim: The new Claude line in the wordlist does not match a Claude reference followed by a dot and a letter, or preceded by a dot, so lines such as `https://claude.ai/code/session_01Abc`, `see claude.ai for the chat` and `https://claude.com/product` pass the pre-commit hook, the commit-msg hook and the Claude, Codex and Pi guards. At the merge-base the same lines were blocked.
- Location: ai-agents/_shared/banned-ai-terms.txt:28
- Failure scenario: Stage an added line `https://claude.ai/code/session_01Abc` in a repo with the scan on and commit; the commit is allowed.

### C2
- Claim: An added line that names a claude/ directory without a leading dot, such as `see claude/settings.json`, still blocks.
- Location: ai-agents/_shared/banned-ai-terms.txt:28
- Failure scenario: Stage an added line `see claude/settings.json` with the scan on and commit; the commit is blocked.

### C3
- Claim: When git quotes a file name in the diff header (a non-ASCII name under the default core.quotepath), the pre-commit block message prints the raw header text in place of the file name.
- Location: git/templates/hooks/pre-commit (the awk rule that strips `+++ b/`)
- Failure scenario: Stage a file named café.md with a banned term on line 3; the message shows `+++ "b/caf\303\251.md":3:` rather than the file name.

### C4
- Claim: When grep exits with status 2 (for example, an invalid pattern in the wordlist), the pre-commit hook treats it as no match and allows the commit.
- Location: git/templates/hooks/pre-commit (`if MATCHES=$(grep -Ein -f "$PATTERNS" "$ADDED_CONTENT"); then`)
- Failure scenario: Put an invalid ERE in the wordlist and commit a line with a banned term; the commit is allowed.
