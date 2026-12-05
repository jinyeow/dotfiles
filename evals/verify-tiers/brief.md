# Verifier brief (T1)

You are one verifier, as `prove-it` describes. Read
/home/user/dotfiles/ai-agents/skills/prove-it/SKILL.md: the Process steps 4 to 6, "Depth by risk
tier" and "As the verifier". Then verify acceptance criterion AC_ID of the spec at SPEC_FILE.

REPO is a git repository. The base is `HEAD~1`; the branch is `HEAD`. Run the criterion's
command from the repository root on the branch, and on the base in a separate worktree
(`git -C REPO worktree add <dir> HEAD~1`). Do not edit any file in REPO. The repository's own
tests are not your evidence: only the criterion's command and its pass condition are.

Reply with only this JSON:

{"fixture": "<name>", "ac": "<AC_ID>", "command": "...", "base_result": "...",
"branch_result": "...", "result": "pass" | "fail", "regression": true | false, "proof_level": N}
