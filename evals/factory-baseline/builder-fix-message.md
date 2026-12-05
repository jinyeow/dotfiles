Review round ROUND found these blocking findings:

FINDINGS

Fix them as /home/user/eval-tools/skills/fix-findings/SKILL.md "Who fixes" says for the
builder: check each finding against the code first and reject one that is wrong or not worth
fixing, with a reason; otherwise make the minimal in-scope fix, with a failing test first where
its fix_verification is `test`; run the checks; and commit one fix-unit at a time. Fix nothing
else. Report each finding as fixed (with the commit) or rejected (with the reason).
