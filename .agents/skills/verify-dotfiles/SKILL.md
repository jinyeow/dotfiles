---
name: verify-dotfiles
description: Verify a change to this dotfiles repo by running its CI checks locally (Pester shards, Neovim startup, stylua, shellcheck, yamllint, PSScriptAnalyzer, setup.sh smokes) and reading the feature map of which check covers which area. Use before claiming a change in this repo works, when choosing which tests prove a change, or when a CI job fails and needs reproducing.
---

`verify.ps1` in this folder runs the Linux jobs of `.github/workflows/ci.yml` on this machine. A pass here predicts a pass in CI for everything except the Windows shards and gitleaks.

## Commands

Run from the repo root:

```
pwsh .agents/skills/verify-dotfiles/verify.ps1 doctor                 # tools, versions, how to install a missing one
pwsh .agents/skills/verify-dotfiles/verify.ps1 <check> [-Json]        # one check
pwsh .agents/skills/verify-dotfiles/verify.ps1 pester -Path tests/X.Tests.ps1 [-Json]
pwsh .agents/skills/verify-dotfiles/verify.ps1 all -Json              # everything, about 5 minutes
pwsh .agents/skills/verify-dotfiles/verify.ps1 scenarios -Spec <id>-<slug> -Commit <sha> # a spec's frozen scenarios; not part of all
```

| Check | Mirrors CI job | Time |
|---|---|---|
| `pester` | Pester (Ubuntu 1/2, 2/2): every test file in its own `pwsh`, one per core, failing files' logs printed | about 4 min on 4 cores; seconds with `-Path` |
| `nvim` | Neovim minimal-profile startup smoke | seconds |
| `stylua` | stylua --check (nvim) | seconds |
| `shellcheck` | shellcheck (active shell); the file list is read from ci.yml | seconds |
| `yamllint` | yamllint (tracked YAML); `.yamllint.yml` turns on only the colons rule, so a key has no space before its colon | seconds |
| `pssa` | PSScriptAnalyzer, run on Linux; CI runs it on Windows | about 20 s |
| `setup-sh` | setup.sh -m all --dry-run and --clean-backups smokes | seconds |
| `scenarios` | none: CI never runs a model | seconds; a few minutes and one model run per scenario that drives an agent |

Exit code 0 means every check passed, 1 that one failed and 2 that a tool is missing. With `-Json`, each result carries `Status` (pass, fail or missing), `Detail` (the last lines of output) and `Log` (the full output). Quote the log lines as evidence; do not summarise a failure from memory.

Run the narrowest check first (`pester -Path` for the suites the feature map names), then `all` before handing the change on.

## Feature map

Each area lists where it lives and what proves it works. A test file not named here still runs: `pester` runs every file in `tests/`, and CI's last shard runs every file not listed in `.github/scripts/Invoke-PesterShard.ps1`.

| Area | Source | Proof |
|---|---|---|
| PowerShell profile, deferred phases | `powershell/` | `pester -Path tests/setup.Tests.ps1, tests/profile-environment.Tests.ps1, tests/profile-load.Tests.ps1`; `pssa` |
| Prompt, jj/git status, exit code, CWD | `powershell/Profile/Set-Prompt.ps1` | `tests/Set-Prompt.Tests.ps1` |
| Profile modules and pickers | `powershell/Modules/` | `tests/StagingNote.Tests.ps1`, `tests/AzCliAccount.Tests.ps1`, `tests/fzf-pickers.Tests.ps1` |
| Git config and hooks | `git/` | `tests/git-config.Tests.ps1`, `tests/git-templates-*.Tests.ps1`, `tests/git-work-hooks.Tests.ps1`, `tests/prepare-commit-msg.Tests.ps1`, `tests/ctags-hook.Tests.ps1`; `shellcheck` |
| Neovim | `nvim/` | `nvim`; `stylua`; `tests/nvim-statusline.Tests.ps1`, `tests/nvim-pwsh-resolve.Tests.ps1`, `tests/nvim-keymaps-autocmds.Tests.ps1`, `tests/nvim-lsp.Tests.ps1` |
| tmux plugin loader | `tmux/plugins.sh` | `tests/tmux-plugins.Tests.ps1`; `shellcheck` |
| Linux installer | `setup.sh` | `setup-sh`; `tests/setup-sh.Tests.ps1`; `shellcheck` |
| Windows installer | `setup.ps1` | `tests/setup.Tests.ps1`, `tests/setup-git.Tests.ps1`, `tests/setup-bat.Tests.ps1` (Windows parts run only in CI) |
| Claude Code hooks | `claude/` | `tests/no-claude-session-trailer.Tests.ps1`, `tests/statusline-command.Tests.ps1`, `tests/block-*.Tests.ps1`, `tests/warn-*.Tests.ps1` |
| Codex CLI hooks | `codex/` | `tests/codex-*.Tests.ps1`; `shellcheck` |
| Pi extensions | `pi/` | `tests/pi-*.Tests.ps1` |
| Spec template and lint | `ai-agents/skills/formalize-spec/` | `tests/spec-lint.Tests.ps1` |
| Scenario runner | `verify.ps1 scenarios` | `tests/verify-dotfiles.Tests.ps1` |
| Agent skills and instructions | `ai-agents/`, `AGENTS.md` | `tests/agent-skills.Tests.ps1`, `tests/installed-skill-projections.Tests.ps1`, `tests/instruction-hierarchy.Tests.ps1`, `tests/public-repo-hygiene.Tests.ps1` |
| psmux, winget, Windows Terminal | `psmux/`, `winget/`, `windowsterminal/` | `tests/psmux.Tests.ps1`, `tests/winget-packages.Tests.ps1`; Windows behaviour runs only in CI's Windows shards |

## Scenarios

A Scenario is the case that proves one acceptance criterion. Its frozen script `AC<n>-<slug>.ps1`
lives in `scenarios/<id>-<slug>/`, the spec's folder, with `frozen.sha256`. The script's first line
is `# Base: red "<regex>"` or `# Base: same`. It takes `-Repo <checkout under test>` and
`-Out <folder>`, prints its transcript and ends with one `PASS:` or `FAIL:` line.

`/formalize-spec` writes the folder as untracked files and runs it on the base. On approval,
`/critique-spec` freezes it as the first commit of the build branch. No slice may change it.

`verify.ps1 scenarios -Spec <id>-<slug> -Commit <sha>` is the Scenario runner. It checks the
folder against `frozen.sha256` and refuses to run, naming the file, when a scenario changed. It
runs each scenario in a fresh detached worktree of `<sha>`, with its own HOME and temp folder, and
removes that worktree after, so nothing one scenario writes reaches the next. It prints each transcript, then one Evidence row per scenario:
`| <scenario> | <commit> | <exit code> | <key output> | <PASS, RED or FAIL> |`. The key output
is the last non-empty line. PASS is exit 0; RED is a non-zero exit whose output matches the `red`
signature; anything else is FAIL. The runner exits 0 only when every row is PASS.

A scenario that drives a skill starts a headless Claude Code session in a fixture repo, with
`CLAUDE_CONFIG_DIR` pointing at a scratch config whose `skills/` links to the checkout's
`ai-agents/skills/`. It needs a signed-in `claude` CLI and costs a model run. CI does not run
scenarios.

## Known differences from CI

- The Windows Pester shards and gitleaks run only in CI. A change to Windows-only behaviour is verified by CI.
- Two tests in `tests/git-templates-ai-reference-hook.Tests.ps1` skip when run as root, because root reads a file that the test denies access to.
- When `HOME` is `/root`, the script gives Pester a scratch `HOME` at `~/.cache/verify-dotfiles-home`: `tests/TestSafety.Tests.ps1` builds an ancestor of home with `Split-Path`, which returns nothing for `/root`, and a `HOME` inside the temp folder trips its guard tests.
- The cloud environment keeps git 2.54 or later and stylua in `/opt/factory-tools/bin`; the script puts that folder first on `PATH`. With older git, the config-hook suites in `tests/git-config.Tests.ps1` skip.
