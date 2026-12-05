---
name: verify-dotfiles
description: Verify a change to this dotfiles repo by running its CI checks locally (Pester shards, Neovim startup, stylua, shellcheck, PSScriptAnalyzer, setup.sh smokes) and reading the feature map of which check covers which area. Use before claiming a change in this repo works, when choosing which tests prove a change, or when a CI job fails and needs reproducing.
---

`verify.ps1` in this folder runs the Linux jobs of `.github/workflows/ci.yml` on this machine. A pass here predicts a pass in CI for everything except the Windows shards and gitleaks.

## Commands

Run from the repo root:

```
pwsh .agents/skills/verify-dotfiles/verify.ps1 doctor                 # tools, versions, how to install a missing one
pwsh .agents/skills/verify-dotfiles/verify.ps1 <check> [-Json]        # one check
pwsh .agents/skills/verify-dotfiles/verify.ps1 pester -Path tests/X.Tests.ps1 [-Json]
pwsh .agents/skills/verify-dotfiles/verify.ps1 all -Json              # everything, about 5 minutes
```

| Check | Mirrors CI job | Time |
|---|---|---|
| `pester` | Pester (Ubuntu 1/2, 2/2) through `.github/scripts/Invoke-PesterShard.ps1` | about 4 min; seconds with `-Path` |
| `nvim` | Neovim minimal-profile startup smoke | seconds |
| `stylua` | stylua --check (nvim) | seconds |
| `shellcheck` | shellcheck (active shell); the file list is read from ci.yml | seconds |
| `pssa` | PSScriptAnalyzer, run on Linux; CI runs it on Windows | about 20 s |
| `setup-sh` | setup.sh -m all --dry-run and --clean-backups smokes | seconds |

Exit code 0 means every check passed, 1 that one failed and 2 that a tool is missing. With `-Json`, each result carries `Status` (pass, fail or missing), `Detail` (the last lines of output) and `Log` (the full output). Quote the log lines as evidence; do not summarise a failure from memory.

Run the narrowest check first (`pester -Path` for the suites the feature map names), then `all` before handing the change on.

## Feature map

Each area lists where it lives and what proves it works. A test file not named here still runs: the last Linux shard runs every file not listed in `Invoke-PesterShard.ps1`.

| Area | Source | Proof |
|---|---|---|
| PowerShell profile, deferred phases | `powershell/` | `pester -Path tests/setup.Tests.ps1`; `pssa` |
| Prompt, jj/git status, exit code, CWD | `powershell/Profile/Set-Prompt.ps1` | `tests/Set-Prompt.Tests.ps1` |
| Profile modules and pickers | `powershell/Modules/` | `tests/StagingNote.Tests.ps1`, `tests/AzCliAccount.Tests.ps1`, `tests/fzf-pickers.Tests.ps1` |
| Git config and hooks | `git/` | `tests/git-config.Tests.ps1`, `tests/git-templates-*.Tests.ps1`, `tests/git-work-hooks.Tests.ps1`, `tests/prepare-commit-msg.Tests.ps1`, `tests/ctags-hook.Tests.ps1`; `shellcheck` |
| Neovim | `nvim/` | `nvim`; `stylua`; `tests/nvim-statusline.Tests.ps1`, `tests/nvim-pwsh-resolve.Tests.ps1` |
| Linux installer | `setup.sh` | `setup-sh`; `tests/setup-sh.Tests.ps1`; `shellcheck` |
| Windows installer | `setup.ps1` | `tests/setup.Tests.ps1`, `tests/setup-git.Tests.ps1`, `tests/setup-bat.Tests.ps1` (Windows parts run only in CI) |
| Claude Code hooks | `claude/` | `tests/no-claude-session-trailer.Tests.ps1`, `tests/statusline-command.Tests.ps1`, `tests/block-*.Tests.ps1`, `tests/warn-*.Tests.ps1` |
| Codex CLI hooks | `codex/` | `tests/codex-*.Tests.ps1`; `shellcheck` |
| Pi extensions | `pi/` | `tests/pi-*.Tests.ps1` |
| Agent skills and instructions | `ai-agents/`, `AGENTS.md` | `tests/agent-skills.Tests.ps1`, `tests/installed-skill-projections.Tests.ps1`, `tests/instruction-hierarchy.Tests.ps1`, `tests/public-repo-hygiene.Tests.ps1` |
| psmux, winget, Windows Terminal | `psmux/`, `winget/`, `windowsterminal/` | `tests/psmux.Tests.ps1`, `tests/winget-packages.Tests.ps1`; Windows behaviour runs only in CI's Windows shards |

## Known differences from CI

- The Windows Pester shards and gitleaks run only in CI. A change to Windows-only behaviour is verified by CI.
- Two tests in `tests/git-templates-ai-reference-hook.Tests.ps1` skip when run as root, because root reads a file that the test denies access to.
- When `HOME` is `/root`, the script gives Pester a scratch `HOME` at `~/.cache/verify-dotfiles-home`: `tests/TestSafety.Tests.ps1` builds an ancestor of home with `Split-Path`, which returns nothing for `/root`, and a `HOME` inside the temp folder trips its guard tests.
- The cloud environment keeps git 2.54 or later and stylua in `/opt/factory-tools/bin`; the script puts that folder first on `PATH`. With older git, the config-hook suites in `tests/git-config.Tests.ps1` skip.
