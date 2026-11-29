# AGENTS.md

## Scope and safety

This repository contains Windows/PowerShell and Linux/WSL dotfiles. Active development
is on the Windows-side configuration ([`powershell/`](powershell/), [`nvim/`](nvim/),
[`psmux/`](psmux/), [`zellij/`](zellij/), [`herdr/`](herdr/), [`yazi/`](yazi/),
[`git/`](git/), [`curl/`](curl/), [`winget/`](winget/),
[`windowsterminal/`](windowsterminal/), the profile-loaded tool configs, and the AI-agent
modules). [`bash/`](bash/) and [`tmux/`](tmux/) are active on Linux machines. The rest of
the Linux snapshot ([`config/`](config/), [`i3/`](i3/), [`vim/`](vim/), etc.) is legacy;
touch it only when explicitly requested.

Do not widen a task into installer projection, skill rehoming, or agent-directory
reclassification. Keep deferred PowerShell/profile work and asynchronous prompt work
off startup. Preserve safety hooks and fail-open behavior where their source specifies
it. Keep jj prompt detection ahead of git, preserve prompt exit-code/CWD handling, and
keep Neovim on native APIs with its lockfile updated alongside plugin edits.

Use non-interactive git commands. Do not add secrets or stage files unless delivery
explicitly requires it. Before finishing, run `git diff --check`, focused tests, and the
relevant full suite; use
[`PSScriptAnalyzerSettings.psd1`](PSScriptAnalyzerSettings.psd1) for PowerShell analysis.
Local Pester runs on Windows need Git bash ahead of WSL's `C:\Windows\System32\bash.exe` on
PATH, because WSL bash cannot open the Windows paths that the bash-script tests pass. Fix:
`$env:Path = "C:\Program Files\Git\bin;$env:Path"`.

## Authority index

Read the listed source before changing a subsystem; tests are part of its contract.
These are repository paths, so this routing works without runtime-specific imports.

| Task or subsystem | Authoritative detail |
| --- | --- |
| PowerShell profile and deferred phases | [`powershell/README.md`](powershell/README.md); [`powershell/Microsoft.PowerShell_profile.ps1`](powershell/Microsoft.PowerShell_profile.ps1); [`tests/setup.Tests.ps1`](tests/setup.Tests.ps1) |
| Prompt, jj/git status, exit code, and CWD | [`powershell/Profile/Set-Prompt.ps1`](powershell/Profile/Set-Prompt.ps1); [`tests/Set-Prompt.Tests.ps1`](tests/Set-Prompt.Tests.ps1) |
| Profile-pointed tool configs (fzf, ripgrep, bat, lazygit, eza, tig) | [`powershell/README.md`](powershell/README.md) (Phase 1): env vars point at the repo files via `$env:DOTFILES`; nothing is copied |
| Git config and hooks | [`git/README.md`](git/README.md); [`git/gitconfig`](git/gitconfig); [`git/gitconfig-work`](git/gitconfig-work); [`tests/git-config.Tests.ps1`](tests/git-config.Tests.ps1); hook tests [`tests/prepare-commit-msg.Tests.ps1`](tests/prepare-commit-msg.Tests.ps1), [`tests/git-templates-commit-format-hook.Tests.ps1`](tests/git-templates-commit-format-hook.Tests.ps1), [`tests/git-templates-ai-reference-hook.Tests.ps1`](tests/git-templates-ai-reference-hook.Tests.ps1), [`tests/git-work-hooks.Tests.ps1`](tests/git-work-hooks.Tests.ps1) |
| Neovim APIs and plugins | [`nvim/README.md`](nvim/README.md); [`nvim/init.lua`](nvim/init.lua); [`nvim/lua/`](nvim/lua/); [`nvim/nvim-pack-lock.json`](nvim/nvim-pack-lock.json) |
| psmux | [`psmux/README.md`](psmux/README.md); [`psmux/psmux.conf`](psmux/psmux.conf) |
| Zellij | [`zellij/README.md`](zellij/README.md); [`zellij/config.kdl`](zellij/config.kdl) |
| Herdr | [`herdr/README.md`](herdr/README.md); [`herdr/config.toml`](herdr/config.toml) |
| Yazi | [`yazi/yazi.toml`](yazi/yazi.toml); [`yazi/keymap.toml`](yazi/keymap.toml); [`yazi/theme.toml`](yazi/theme.toml); [`yazi/package.toml`](yazi/package.toml) |
| curl | [`curl/README.md`](curl/README.md); [`curl/curlrc`](curl/curlrc). `setup.ps1` copies it to `~/.curlrc` (re-run after an edit); `setup.sh` symlinks it |
| Windows Terminal | [`windowsterminal/README.md`](windowsterminal/README.md); [`windowsterminal/settings.json`](windowsterminal/settings.json). Copied, since Windows Terminal writes the live file back |
| winget packages | [`winget/README.md`](winget/README.md); [`winget/packages.json`](winget/packages.json); [`winget/packages.ps1`](winget/packages.ps1). The Windows package list; the `winget` module only prints the bootstrap command |
| Setup and installers | [`setup.ps1`](setup.ps1); [`setup.sh`](setup.sh); [`tests/setup.Tests.ps1`](tests/setup.Tests.ps1); [`tests/setup-sh.Tests.ps1`](tests/setup-sh.Tests.ps1) |
| Agent workflow configuration | [`docs/agents/`](docs/agents/); [`ai-agents/skills/setup-matt-pocock-skills/SKILL.md`](ai-agents/skills/setup-matt-pocock-skills/SKILL.md) |
| Claude Code hooks and agents | [`claude/README.md`](claude/README.md); [`ai-agents/AGENTS.md`](ai-agents/AGENTS.md); [`claude/settings.json`](claude/settings.json); [`ai-agents/agents/`](ai-agents/agents/) |
| Codex CLI | [`codex/README.md`](codex/README.md); [`codex/config.toml`](codex/config.toml); [`codex/templates/`](codex/templates/) |
| Pi | [`pi/README.md`](pi/README.md); [`pi/settings.json`](pi/settings.json); [`pi/extensions/`](pi/extensions/); [`pi/skills/`](pi/skills/) |

## Shared agent configuration boundaries

[`ai-agents/AGENTS.md`](ai-agents/AGENTS.md) is the global coding-conventions source installed
for Claude Code and Codex CLI; [`claude/CLAUDE.md`](claude/CLAUDE.md) is its Claude-specific
adapter. This root guide carries project guidance only. Pi reads it directly; its tracked
configuration is under [`pi/`](pi/). Do not rely on Claude imports or runtime auto-loading
to discover the authority index.

User-scope agent definitions live under [`ai-agents/agents/`](ai-agents/agents/) and are
projected to Claude Code. Portable skills live under [`ai-agents/skills/`](ai-agents/skills/);
runtime-native skills live under [`claude/skills/`](claude/skills/),
[`codex/skills/`](codex/skills/), and [`pi/skills/`](pi/skills/).
`ai-agents/skills/_shared/` is the projected review-support contract shared by `code-review`,
`refine-until-ready`, and `fix-findings`; the separate `ai-agents/_shared/` holds
the hooks' data: the `banned-ai-terms.txt` wordlist and `destructive-git-rules.json`. Derive projections from these sources; do not create a second
source tree under a runtime module. See [`ai-agents/README.md`](ai-agents/README.md).

## Editing conventions

Use LF, UTF-8, trimmed trailing whitespace, and the repository EditorConfig (four-space
indentation for PowerShell and shell files). Match surrounding style and make the
smallest correct change. The relevant README, source, and tests are the operational
source of truth; [`docs/adr/`](docs/adr/) holds historical rationale, rejected
alternatives, and architectural decisions only.

## Agent skills

### Issue tracker

Issues and specs live in this repo's GitHub Issues (`jinyeow/dotfiles`). See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: root `GLOSSARY.md` and `docs/adr/`. See `docs/agents/domain.md`.
