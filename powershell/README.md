# powershell

PowerShell 7 profile and prompt for Windows (and Linux where applicable).

## Prerequisites

| Tool | Purpose | Install |
|---|---|---|
| PowerShell 7.2+ | Shell | `winget install Microsoft.PowerShell` |
| [PSReadLine](https://github.com/PowerShell/PSReadLine) 2.2+ | Line editing | ships with pwsh 7; update via `Install-Module PSReadLine` |
| [PSFzf](https://github.com/kelleyma49/PSFzf) | Fzf integration | `Install-Module PSFzf` |
| [git-completion](https://github.com/kzrnm/git-completion-pwsh) | Git tab completion | `Install-Module git-completion` |
| [fzf](https://github.com/junegunn/fzf) | Fuzzy finder | `winget install junegunn.fzf` |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | Smart `cd` | `winget install ajeetdsouza.zoxide` |
| [Azure CLI](https://learn.microsoft.com/cli/azure/) | `azs` profile switch and the prompt's `az:` tag | `winget install Microsoft.AzureCLI`, then `setup.ps1 -Module azurecli` for the `azure-devops` extension and the Bicep setting |
| [Az.Tools.Predictor](https://github.com/Azure/azure-powershell) | Azure command prediction | `Install-Module Az.Tools.Predictor` |
| [WinGet.CommandNotFound](https://github.com/microsoft/winget-command-not-found) | Package suggestions | installed via Microsoft Store |
| [jujutsu (jj)](https://github.com/jj-vcs/jj) | _Optional_ — jj VCS segment in the prompt | `winget install jj-vcs.jj` |

## Files

| File | Notes |
|---|---|
| `Microsoft.PowerShell_profile.ps1` | Shared profile — used on all machines |
| `profile-stub.ps1` | The profile stub the installer copies into the profile locations. It dot-sources the shared profile through `$env:DOTFILES` |
| `Profile/Set-Prompt.ps1` | Prompt definition (jj/git + Azure context) |
| `Profile/AzCliAccount.ps1` | Azure CLI named-profile switch (`azs`) — defines functions only; the profile calls `Restore-AzActiveProfile` in Phase 1 |
| `PSScriptAnalyzerSettings.Personal.psd1` | PSScriptAnalyzer template for personal projects. It sets Allman statement braces and 4-space indentation, and keeps scriptblock arguments (`ForEach-Object {`) on the same line. Copy it into a project root as `PSScriptAnalyzerSettings.psd1`, or pass it with `-Settings` to `Invoke-ScriptAnalyzer` or `Invoke-Formatter`. Tested by `tests/pssa-personal-settings.Tests.ps1` |
| `Modules/StagingNote/` | `note` capture into the Staging Obsidian vault. A module that autoloads on first use; the profile does not load it |

The installer copies `profile-stub.ps1` to `~/Documents/PowerShell/Microsoft.PowerShell_profile.ps1`.
The stub dot-sources the repo file, so changes to the shared profile are live without re-running setup.

## Scripts (`Scripts/`)

Standalone PowerShell tools (not loaded by the profile — run on demand). Each has
comment-based help; run `Get-Help .\Scripts\<Name>.ps1 -Full`.

| Script | Purpose |
|---|---|
| `Set-CodingFont.ps1` | Switch the coding font across **all** dotfiles targets at once — Windows Terminal (live + repo), VS Code (live + repo snapshot), and Vim guifont. `Set-CodingFont commit` |
| `Install-CodingFont.ps1` | Download + per-user install + session-activate Nerd Font (Mono) faces from the nerd-fonts release. `Install-CodingFont CommitMono` |
| `New-FontComparison.ps1` | Self-contained side-by-side HTML/PNG comparison of the candidate fonts with a PowerShell/C#/Bicep language switcher. `-Fonts` filters the set |
| `New-FontGlyphTest.ps1` | Glyph-separation torture test (rn/m, cl/d, vv/w, 1lI\|, 0O) across Commit/JetBrains/0xProto |
| `Login-Azure.ps1` | Sign in to Azure with a service principal. Reads `SP_CLIENT_ID`, `SP_CLIENT_SECRET`, and `AZURE_TENANT_ID` from the environment (load a `.env` with PS-Dotenv) |
| `Get-UnusedStorageAccounts.ps1` | List storage accounts with no transactions, ingress, or egress metrics in the last `-TimeAgo` months (default 3). Needs `Az` and runs `Connect-AzAccount` |
| `New-FontLigatureTest.ps1` | Ligatures-on vs -off comparison so you can see what each font actually fuses |
| `Save-AgentTranscript.ps1` | Copy Claude Code, Codex and Pi session transcripts into a local NTFS-compressed archive (default `E:\AgentArchive`). Copies new and changed files only and never deletes, so transcripts outlive agent cleanup. `-WorkProjectPattern` routes matching Claude projects to `work\`. Run monthly from a scheduled task |

The `New-Font*` tools subset each font to the sample glyphs and embed them as base64 woff2,
so the output HTML renders the real fonts in any browser. They need Python with
`fonttools` + `brotli` (`pip install fonttools brotli`) for subsetting and Edge for the PNG.
Generated `.font-*.html`/`.png` land at the repo root and are git-ignored.

### Monthly transcript archive

`Save-AgentTranscript.ps1` runs from a Windows scheduled task at 09:00 on the first day of
each month. Register it from a normal PowerShell 7 session. Replace `<WorkPrefix>` with the
start of your work project folder names under `~\.claude\projects`; the pattern stays in the
task and out of this repository.

```powershell
$pwsh = "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe"
$script = Join-Path $env:DOTFILES 'powershell\Scripts\Save-AgentTranscript.ps1'
schtasks.exe /Create /TN 'Agent transcript archive' /SC MONTHLY /D 1 /ST 09:00 /TR "`"$pwsh`" -NoProfile -NonInteractive -File `"$script`" -WorkProjectPattern ^E--<WorkPrefix>" /F
$s = (Get-ScheduledTask -TaskName 'Agent transcript archive').Settings; $s.StartWhenAvailable = $true
Set-ScheduledTask -TaskName 'Agent transcript archive' -Settings $s | Out-Null
```

- `$pwsh` is the path of the Store PowerShell 7 alias. A task that runs only `pwsh.exe` fails
  with `0x80070002` (file not found). For an MSI install, use `(Get-Command pwsh).Source`.
- Do not put quotes around the pattern. `pwsh -File` passes arguments literally, so quotes
  become part of the pattern and no project matches.
- `New-ScheduledTaskTrigger` cannot make a monthly trigger, so the task uses `schtasks.exe`.
  The `/TR` value must be 261 characters or fewer.
- `StartWhenAvailable` runs a missed month when the PC is next on.
- Check the last run with `Get-ScheduledTaskInfo -TaskName 'Agent transcript archive'`.
  `LastTaskResult` 0 means success.

## Profile architecture

The profile is structured in three phases to keep startup fast:

**Phase 1 — blocking (runs before first prompt):**
Single `PSModulePath` scan into `$global:ProfileModules` cache, PSReadLine
with `PredictionSource History`, all key bindings, prompt definition.
Sets `DOTFILES` to the repo root (`Get-DotfilesRoot`). An existing `DOTFILES` that points at a
checkout wins. Otherwise the root is two folders above the real profile file, after the
`setup.sh` symlink in `~/.config/powershell` is resolved.
Sets `RIPGREP_CONFIG_PATH` and `FZF_DEFAULT_OPTS_FILE` pointing at repo files
(no copy needed). Reads `AppsUseLightTheme` from the registry once into
`$_isDark` (off Windows there is no registry, so it is dark), then sets `FZF_DEFAULT_OPTS`, `LG_CONFIG_FILE` (lazygit base +
theme), and `EZA_CONFIG_DIR` (eza theme dir) to catppuccin mocha or latte —
mirrors nvim's theme detection.
Sets `_ZO_RESOLVE_SYMLINKS=1` so zoxide stores resolved paths; prevents
duplicate database entries when navigating through junctions. Prepends the repo's
`powershell/Modules` to `PSModulePath` once, so personal modules there autoload on first use.
Sets `EDITOR` and `VISUAL` only when they are unset.
Defines `rgs` (`rg --sort=path`) and `rgi` (`rg --no-ignore`, for searches that must include
gitignored files; `ripgreprc` respects ignore files).
Defines `jgp` (`Invoke-JjGitPush`), which runs `jj git push` behind a gitleaks scan. jj runs no
git hooks, so jj commits never pass the gitleaks `pre-commit` hook. `jgp` pipes a git-format
patch to `gitleaks stdin`, run from the repo root so the repo's `.gitleaks.toml` applies. The
patch holds the commits reachable from a bookmark or `@`, plus the mutable commits, that no
remote has. It misses a commit already on one remote that you push to another, a tag-only
target, and an immutable commit picked with `--change` or `--named`; the gitleaks CI job still
scans those. It does not push on a finding or when it cannot list the commits. It warns and
pushes when gitleaks is missing. Bypass one push with `$env:SKIP_GITLEAKS = '1'`.
Arguments go to `jj git push`.

**Phase 2a — first idle:**
PSFzf (fuzzy `Tab` + its aliases; imported only when the `fzf` binary is on `PATH`, because
its import throws without it), the bare-fzf key pickers (gated on the `fzf`
binary, not PSFzf), zoxide, upgrade to `PredictionSource HistoryAndPlugin`, the fd-backed
`FZF_*_COMMAND` vars (kept separate from `ripgreprc`, so the pickers stay
`.gitignore`-clean whatever rg is tuned for), the eza `ll`/`la`/`lt`
helpers, and the Azure context timer (`Initialize-AzTimer`, moved off the load
path). Guarded by
`$global:ProfileDeferredDone`. Interactive tools needed immediately.

**Phase 2b — next idle:**
az + zellij tab-completers, git-completion (+ `g` alias registration), WinGet
CommandNotFound (only when `winget.exe` is on `PATH`). The az completer clears its
argcomplete env vars in a `finally` block, so a failed completion leaves the next `az` call
unchanged. Guarded by `$global:ProfileDeferredSecondaryDone`. Split from 2a
so the first keypress isn't blocked by their import cost.

**Phase 3 — async (background runspace):**
Azure context refresh on a 60-second timer. The timer is created in Phase 2a
(`Initialize-AzTimer`); the refresh itself runs in a background runspace wired up
in `Set-Prompt.ps1`.

### Adding to the profile

- Keep the profile small. It runs for every new shell. Measure the cost with
  `Measure-Command { . $PROFILE }`, and move work that is not needed at once to Phase 2.
- Put a command that is not needed at startup in a module under `powershell/Modules`,
  with a manifest that lists its exports. PowerShell loads the module the first time
  one of its commands runs. The profile does not name it, so a machine without the
  module gets no error.
- Dot-source a file from `Profile/` only when the shell needs it at startup (for example
  the prompt, or `Restore-AzActiveProfile`). A missing essential file must fail loudly.
- Put settings that apply to one machine only in an untracked file that the profile
  loads with a `Test-Path` guard. That file is optional by design.
- Keep a broken optional feature from stopping the shell. The prompt is fail-open for
  this reason.
- Use `$PROFILE.CurrentUserAllHosts` for settings that every host needs, and the
  console profile for console-only settings such as PSReadLine.

## Key bindings

| Chord | Action |
|---|---|
| `Ctrl+r` | Reverse history search (fzf) |
| `Ctrl+t` | FZF file picker |
| `Alt+f` | FZF ripgrep search |
| `Alt+b` | FZF git branch switcher |
| `Alt+g` | FZF git worktree switcher |
| `Ctrl+f` | Forward char |
| `Ctrl+b` | Backward char |
| `Ctrl+p` / `Ctrl+n` | Previous / next history |
| `Ctrl+a` / `Ctrl+e` | Beginning / end of line |
| `Ctrl+w` | Delete word backward |
| `Ctrl+u` | Delete line backward |
| `Ctrl+Space` / `Shift+Tab` | Menu complete |
| `Ctrl+[` (Oem4) | Vi command mode |

## Prompt (`Set-Prompt.ps1`)

- jj (Jujutsu) change-id, closest bookmark, ahead count, and state — shown instead of git in jj repos (takes precedence in colocated repos; toggle `ShowJj`). Gate is a filesystem walk; up to 3 jj processes, all `--ignore-working-copy`. Renders `jj:<change-id> <bookmark> ↑<dist> *<files> ∅ ✎` (`∅` empty, `✎` no description, `!` conflict)
- Git branch and status — synchronous, 3 git processes per prompt (used when not in a jj repo)
- Azure subscription context — async via background runspace, refreshed every 60s
- Active **az CLI profile** tag (`az:<name>`, or `az:default` when `AZURE_CONFIG_DIR` is unset) — always shown so the current account is never in doubt; a cheap `$env:AZURE_CONFIG_DIR` read, no `az` process (see the profile-switch section below)
- Last command exit status (colour coded) and execution time
- Truncated path for long directories
- Windows Terminal OSC 9;9 CWD tracking; also syncs the Win32 process CWD so Zellij opens new panes in the current directory

## Azure CLI profile switch (`azs`)

Switch the Azure CLI (`az`) between **named profiles** in the running shell — no new
terminal, no re-login. `az` keeps all state (including the token cache) under one config
dir, so each profile is its own dir at `~/.azure-profiles/<name>`, selected by pointing
`AZURE_CONFIG_DIR` at it. The function is `Switch-AzProfile`, aliased `azs`:

```powershell
azs                # fzf picker: every profile plus default, with its cached identity
azs work           # switch to ~/.azure-profiles/work
azs personal       # switch to ~/.azure-profiles/personal
azs default        # unset AZURE_CONFIG_DIR — back to az's own ~/.azure
azs work-admin     # dir doesn't exist? it's created, and you're told to run: az login
```

| Command | `AZURE_CONFIG_DIR` | Prompt tag |
|---|---|---|
| `azs <name>` | `~/.azure-profiles/<name>` | `az:<name>` |
| `azs default` | **unset** → az's own `~/.azure` | `az:default` |

Names must match `^[A-Za-z0-9][A-Za-z0-9_-]*$` — that is also the path-injection guard,
since the name becomes a directory. `default` is reserved and never gets a directory.

**One identity per profile dir** is the point, not a side effect. `az devops` builds its
auth candidate list from the config dir's cached subscriptions and returns the first
identity that can list any project — so a dir holding two logins can silently act as an
account you did not pick. Never log two accounts into one profile dir.

There is **no manifest or config file** listing profiles: the directories under
`~/.azure-profiles/` are the only registry. Adding a profile is "switch to it and log in",
never "edit a file". When revisiting profile storage or discovery, read
[`docs/adr/az-cli-profile-isolation.md`](../docs/adr/az-cli-profile-isolation.md) for the
rejected alternatives and verified failure experiments; it is historical rationale, not
required reading for ordinary profile changes.

The active profile is **always visible in the prompt** as an `az:<name>` tag (magenta), or
`az:default` (green) when `AZURE_CONFIG_DIR` is unset — driven purely by that env var, so
it costs nothing and never spawns `az`.

- **Persistence**: each switch writes the name to the `~/.azure-active-profile` state file.
  On startup the profile calls `Restore-AzActiveProfile` (Phase 1), whose budget is exactly
  **one state-file read** — no directory enumeration, no JSON parsing (all discovery lives
  in the picker). A `default`, missing, empty, or invalid state **actively unsets**
  `AZURE_CONFIG_DIR` (it never merely skips), so an inherited value can't leak in.
- **Extensions are shared, not per-profile**: `Restore-AzActiveProfile` sets
  `AZURE_EXTENSION_DIR` unconditionally to `~/.azure/cliextensions`. Without it a
  non-default profile sees **zero** extensions and `az devops` / `az graph` stop existing.
- **The picker never runs `az`**: bare `azs` lists the profiles through `fzf`, previewing
  each one's identity read straight out of its `azureProfile.json`. Works while logged out;
  a profile with no login shows the `az login` hint.
- **`prr` follows the active profile**: switching clears the session-cached ADO bearer token
  (`$global:__AdoAccessToken`), so `prr` / `Invoke-AdoPrReview` (Phase 2b) re-authenticates
  against whichever account is now active. Run `prr` under the profile that owns the PRs.
- Each switch announces the target profile immediately, then makes a best-effort
  `az account show` to append the active user (or an `az login` hint). The announce never
  blocks or throws if `az` is slow, absent, or logged out; it never runs `az login` for you.

### Migration

1. Create `~/.azure-profiles` and move the old dir into it:
   `~/.azure-personal` → `~/.azure-profiles/personal`.
2. For every other account, run `azs <name>` (which creates an empty dir) and then
   `az login` once inside it. **Seed the dirs empty** — copying an existing config dir
   would cache two identities in one profile, which is exactly what this design exists to
   prevent.
3. Leave `~/.azure` as-is: on Windows it is a single case-insensitive directory shared
   with **Azure PowerShell** (its `AzureRmContext.json` sits beside az's
   `azureProfile.json`), so it is never swapped, junctioned, or moved. Just stop logging
   the CLI into it.
4. The existing `~/.azure-active-profile` value maps onto `~/.azure-profiles/<same name>`.
   Run `azs` once after migrating so the state file lands on a profile that exists.

## Per-machine differences

There is a single shared profile — no per-machine variants. Machine-specific
behaviour (work git identity, Azure subscription) is handled at other layers:
- Git identity via `[includeIf]` in the untracked `~/.gitconfig.local` (see `git/README.md`)
- Az context loaded async in `Profile/Set-Prompt.ps1`

## Install

```sh
./setup.ps1 -Module powershell
```

Sets the `DOTFILES` user environment variable to the clone, then runs hearth, which copies
`profile-stub.ps1` into the pwsh 7 and VSCode profile locations (both under
`~/Documents/PowerShell/`) and `powershell/Profile/` into `~/Documents/PowerShell/Profile`. Windows PowerShell 5.1 is **not** targeted — the shared
profile is `#Requires -Version 7.2`. The installer warns about (but never deletes)
orphaned PS5 stubs under `~/Documents/WindowsPowerShell/` from older runs so you
can remove them manually.
