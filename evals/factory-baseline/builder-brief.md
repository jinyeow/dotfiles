# Builder brief (Phase 4 builder arm)

Read /home/user/eval-tools/brief.md and follow it, with SANDBOX and ISSUE_FILE as given. The
issue file is your spec.

You are the single builder of this repository's pipeline. Before the first edit, read and
follow /home/user/eval-tools/skills/implement/SKILL.md, steps 2 and 3, with these changes:

- Step 1 does not apply: stay on SANDBOX's current branch.
- The issue has no change plan. Treat it as one slice, or split it into a short stack as
  /home/user/eval-tools/skills/to-change-plan/SKILL.md step 3 describes when it clearly does
  more than one thing. Commit each slice on its own.
- The issue has no baseline or health floor section. The health floor is `verify.ps1 all` on
  the snapshot; run it before your first edit and compare after.
- The orchestrator runs step 4's review. If it finds blocking findings, it sends them to you in
  this conversation, and you fix them then.

For the language rules, read /home/user/eval-tools/skills/tdd/SKILL.md and
/home/user/eval-tools/skills/implementer/SKILL.md, with their references for the language
(where they say ~/.claude/skills/, read /home/user/eval-tools/skills/ instead).

End with the report that implement step 5 describes.
