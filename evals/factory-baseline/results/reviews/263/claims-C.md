Diff: `git -C /home/user/eval-runs/263-pipeline diff caf800380c4a05e0fd40320089642f617970666e 2aa0507 -- . ':!.agents'`. Head 2aa0507, merge-base caf800380c4a05e0fd40320089642f617970666e.
Facts: /home/user/eval-runs/facts-263-pipeline.md. Spec: /home/user/eval-tools/issues/263.md.

### C9
- Claim: git/README.md and the wordlist header describe the exemption as a name with a file extension, while the pattern exempts any Claude followed by a dot and a letter (for example Claude.ai, Claude.Foo, Claude.md.bak).
- Location: git/README.md (new paragraph after the `git config work.aiReferenceScan false` block); ai-agents/_shared/banned-ai-terms.txt header
- Failure scenario: A reader expects `Claude.ai` to block, as the docs list only file extensions.

### C10
- Claim: The edit to pi/README.md joined a wrapped sentence into one line much longer than the rest of the paragraph.
- Location: pi/README.md:59
- Failure scenario: The paragraph's line wrapping is inconsistent.

### C11
- Claim: Lines this change revised in git/README.md (the "Scoped to work repos only" line) and in the pre-commit comment ("match nothing. Any wordlist that yields zero usable patterns") contain an em-dash, which SANDBOX/AGENTS.md's writing rules forbid in text written or revised.
- Location: git/README.md; git/templates/hooks/pre-commit
- Failure scenario: The revised lines break the repository's writing rule.
