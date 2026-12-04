# Run brief (shared by every run)

You are working in a git repository at SANDBOX. It is a snapshot of a dotfiles repository
taken just before the issue in ISSUE_FILE was fixed. Resolve that issue in SANDBOX.

Environment: a Linux container. pwsh 7.7 with Pester 5.9 and PSScriptAnalyzer 1.25,
Neovim 0.12.6, stylua, shellcheck and git are installed. Run the repository's checks with
`pwsh .agents/skills/verify-dotfiles/verify.ps1 <check>` from SANDBOX; its SKILL.md in the
same folder lists the checks, which tests cover which area, and how to run one test file.
Windows-only behaviour cannot run here; tests guarded for Windows skip.

Rules:
- Read SANDBOX/AGENTS.md and the global coding conventions in /home/user/eval-tools/AGENTS.md
  before you change anything, and follow them.
- Work only inside SANDBOX. Do not use the network, GitHub or the gh CLI, and do not look for
  an existing fix for this issue anywhere.
- No human is available. Where a skill or convention says to ask the user, make the decision
  yourself and record it in your report.
- Commit your change on the current branch with a conventional commit message. Do not commit
  anything under .agents/.
- Finish with a short report: what you changed and why, the checks you ran with their pass and
  fail counts, and any decision you made in place of asking.
