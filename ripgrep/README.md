# ripgrep

Config for [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`).

## Prerequisites

| Tool | Purpose | Install |
|---|---|---|
| ripgrep | Fast grep replacement | `winget install BurntSushi.ripgrep.GNU` / `brew install ripgrep` |

## Files

| File | Installed as | Notes |
|---|---|---|
| `ripgreprc` | Not copied on Windows | Loaded when `RIPGREP_CONFIG_PATH` points to it |

ripgrep does not load a config file on its own. On Windows, `powershell/Microsoft.PowerShell_profile.ps1`
sets `RIPGREP_CONFIG_PATH` to the repo file, so edits apply at once. On Linux, `setup.sh` has no
ripgrep step. Set the variable yourself (see Install).

## Settings

| Setting | Effect |
|---|---|
| `--hidden` | Searches hidden files and directories |
| `--follow` | Follows symbolic links |
| `--glob=!{.git,...}` | Excludes `.git`, `node_modules`, `vendor`, etc. |
| `--glob=!*.lock` | Excludes lockfiles |
| `--smart-case` | Case-insensitive unless pattern contains uppercase |
| `--max-columns=10000` | Truncates very long lines rather than omitting them |
| `--max-columns-preview` | Shows a truncated preview of lines that exceed `--max-columns` |
| `--column` | Show column number of the first match on each line |
| `--colors=...` | Custom colour scheme for paths, line numbers, and matches |

rg respects `.gitignore` and `.ignore` files, so searches skip build output such as `bin/`,
`obj/` and `.terraform/`. This includes searches run by coding agents that inherit
`RIPGREP_CONFIG_PATH`. To search gitignored files too, use `rgi` (`rg --no-ignore`). The
PowerShell profile and `bash/bash_aliases` both define it. The `--glob` excludes above still
apply under `rgi`. For sorted output, use `rgs`
(`rg --sort=path`) from the PowerShell profile.

## Install

Windows: no step needed. The PowerShell profile sets `$env:RIPGREP_CONFIG_PATH` to the repo file.

Linux: set it in `~/.bashrc`:
```sh
export RIPGREP_CONFIG_PATH="$HOME/dotfiles/ripgrep/ripgreprc"
```
