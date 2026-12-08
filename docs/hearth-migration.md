# Move a Windows PC from links to hearth

Older runs of `setup.ps1` linked most files into the repo with symlinks and junctions, and
copied the rest. `setup.ps1` now places them as copies with
[hearth](https://github.com/jinyeow/hearth) from [`hearth.jsonc`](../hearth.jsonc). These
steps move one PC over. Run them in PowerShell 7 from the dotfiles clone, once per PC. For
the work PC, do the [work PC checks](#work-pc-checks) first.

## What hearth does with the old files

On the first run, hearth has no record of any target, so `hearth plan` sorts them like this:

| Target on the PC | Plan line | What `apply` does |
| --- | --- | --- |
| A symlink or junction from the old `setup.ps1`, or a file under one | `modify` | Removes the link, then writes a copy. The repo files stay as they are |
| Missing | `add` | Writes a copy |
| A real file that the old `setup.ps1` copied or generated | `unmanaged` | Skips it, so `setup.ps1` reports exit 3, until you run `hearth apply <module> --force --backup` |

`hearth import <module>` records the live file as hearth's own. It does not keep a live file
that differs from the repo: the next `apply` sees the repo version as a change and replaces the
live file. Bring a change you want into the repo instead.

hearth copies the working tree, uncommitted changes and untracked or ignored files included.

## 1. Install hearth

Follow [hearth's install steps](https://github.com/jinyeow/hearth#windows) for v0.1.1 or later,
then check it in a new terminal:

```powershell
hearth --version
```

v0.1.0 is the first release that replaces links above a target and removes a ReadOnly link,
which OneDrive can set. Do not use v0.1.0-rc.1.

## 2. Update the repo and bring in what tools wrote

While the links are in place, a tool that writes a placed file writes into the repo. Look at
what is there before hearth copies it:

```powershell
cd $env:DOTFILES
git pull
git status --short --untracked-files=all --ignored -- git/templates nvim vim powershell/Profile zellij psmux yazi claude ai-agents codex pi herdr
```

- Commit the changes you want, such as `nvim/nvim-pack-lock.json` or an agent made with
  `/agents` under `ai-agents/agents/`.
- Where herdr is set up, `claude/settings.json` holds its hook entries, which
  `herdr integration install claude` wrote through the link. They carry this PC's paths, so take them out of the repo file. Step 5
  adds them back to the copy.
- Delete untracked or ignored files you do not want copied to the PC.

## 3. Preview

```powershell
hearth plan --repo $env:DOTFILES | Select-String 'unmanaged|error'
```

Expect `unmanaged` lines for the files that the old `setup.ps1` copied: the git files, the two
PowerShell profiles, the tig files, the psmux plugins, `~/.curlrc`, Windows Terminal's
`settings.json`, the `~/.codex` files and `~/.pi/agent/settings.json`. An `error` line stops
hearth: fix it before you go on.

## 4. Compare each unmanaged file with the repo

```powershell
git diff --no-index -- <live file> <repo file>
```

Copy each change you want to keep into the repo, or into an untracked local file:

| Live file | What to look for |
| --- | --- |
| `~/.gitconfig`, `~/.gitconfig-work` | These were `[include]` stubs. Move any other line, such as one that `git config --global` added, to `~/.gitconfig.local` |
| `Documents\PowerShell\Microsoft.PowerShell_profile.ps1`, `Microsoft.VSCode_profile.ps1` | Lines you added to a stub |
| Windows Terminal's `LocalState\settings.json` | Changes made in the settings UI |
| `~/.psmux/plugins/psmux-continuum/scripts/` | psmux-continuum rewrites these at load. No action needed |
| `~/.codex/config.toml` and the other `~/.codex` files | Lines Codex or you added. Lines with this PC's paths stay out of the repo, so note them to add back |
| `~/.pi/agent/settings.json` | Package pins that `pi install` changed |

## 5. Run setup

```powershell
.\setup.ps1 -Module all
```

hearth places every `add` and `modify` target and keeps a copy of each file it replaces. Each
module with an unmanaged file prints `hearth skipped <module> targets`. Once step 4 is done,
replace those files, naming the modules it listed:

```powershell
hearth apply git powershell tig psmux curl windowsterminal codex pi --repo $env:DOTFILES --force --backup
```

Leave out `windowsterminal` if Windows Terminal is not installed. Then add back any
machine-specific lines you noted in step 4.

## 6. Check the result

1. `hearth plan --repo $env:DOTFILES` exits 0, and its summary line shows only `unchanged`.
2. List the links left in the places setup used. Each one that points into the repo is left
   over from the old setup, such as a junction for a removed skill or an old
   `%LOCALAPPDATA%\nvim` junction:

   ```powershell
   $docs = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
   $roots = "$HOME\.claude", "$HOME\.codex", "$HOME\.pi", "$HOME\.config", "$HOME\.git_templates",
       "$HOME\.psmux", "$HOME\vimfiles", "$env:APPDATA\Zellij", "$env:APPDATA\yazi",
       "$env:LOCALAPPDATA\nvim", $docs
   $links = @(Get-Item $HOME\.* -Force) + @(Get-Item $roots -Force -ErrorAction Ignore) +
       @(Get-ChildItem $roots -Recurse -Force -ErrorAction Ignore) |
       Where-Object { $_.LinkTarget -and $_.LinkTarget -like "$env:DOTFILES*" } |
       Sort-Object FullName -Unique
   $links | Select-Object FullName, LinkTarget
   ```

   Remove them. `Delete()` removes a link and leaves its target alone:

   ```powershell
   $links | ForEach-Object { $_.Attributes = $_.Attributes -band -bnot [IO.FileAttributes]::ReadOnly; $_.Delete() }
   ```

3. A new PowerShell window loads the profile without errors, and `nvim` starts.
4. The git guard finds its rules. This prints a `deny` decision:

   ```powershell
   '{"tool_input":{"command":"git reset --hard"}}' | pwsh -NoProfile -File ~/.claude/block-destructive-vcs.ps1
   ```

5. The commit hooks find their wordlist. In a scratch repo:

   ```powershell
   git init scratch; cd scratch
   git config work.aiReferenceScan true
   git commit --allow-empty -m 'chore: check the hooks'   # commits
   git commit --allow-empty -m 'chore: written by Claude'  # blocked by the AI-reference scan
   ```

6. Once you are happy, remove the backups that the old `setup.ps1` made:
   `.\setup.ps1 -CleanBackups`.

## Roll back

- hearth keeps each file it replaced under
  `%LOCALAPPDATA%\hearth\backups\<UTC time>\C\<path>`. Copy one back to restore it.
- To go back to links, check out the commit before the change (`git switch --detach 25ada6e`)
  and run its `.\setup.ps1 -Module all`. hearth treats the links as `modify` again when you
  return to `main`.

## After the move

The placed files are copies, so:

- Re-run `setup.ps1 -Module <module>` after you change a placed file in the repo.
- A tool's write changes only the copy, and `hearth plan` lists it as `drift`. Copy it into the
  repo if you want it kept. This applies to `~/.claude/settings.json`, agents made with
  `/agents`, Neovim's `nvim-pack-lock.json` after a plugin update, Windows Terminal's
  `settings.json` and the psmux-continuum scripts.
- After you change `claude/settings.json` in the repo, `hearth apply claude` stops on a
  Conflict, because herdr also writes that file. Run
  `hearth apply claude --repo $env:DOTFILES --force --backup`, then `.\setup.ps1 -Module herdr`.
- Put `git config --global` values in `~/.gitconfig.local`: `~/.gitconfig` is a copy that setup
  replaces.

## Work PC checks

The work PC gets the dotfiles as a GitHub zip, without git, and runs only scripts that are
signed or written on that PC. Check each of these before step 1. When one fails, stop and decide
the next step with whoever owns the policy. Do not work around it.

1. Downloads from GitHub releases. Run the two `Invoke-WebRequest` lines from hearth's install
   steps. A proxy or policy refusal means the release cannot come from there.
2. Unsigned programs. `hearth.exe` has no code signature yet. After the install, run
   `hearth --version`. A message that a group policy or an application control policy blocked
   it means AppLocker or Windows Defender Application Control does not allow it.
   [jinyeow/hearth#15](https://github.com/jinyeow/hearth/issues/15) tracks signing it.
3. The execution policy. `Get-ExecutionPolicy -List` shows it. `setup.ps1`, and the shared
   profile that the profile stub loads, are scripts from the zip, so check whether that policy
   lets them run.
4. Documents in OneDrive. `[Environment]::GetFolderPath('MyDocuments')` shows where the
   PowerShell profiles go. hearth and PowerShell both use that folder. hearth v0.1.0 and later
   clear the ReadOnly attribute that OneDrive can set on the old `Profile` junction
   ([jinyeow/hearth#30](https://github.com/jinyeow/hearth/issues/30)).

Without git, step 2 becomes: compare the extracted folder with the previous one by hand, and
copy what you want to keep to a personal clone. Each new zip replaces the folder that
`$env:DOTFILES` points at, so run `.\setup.ps1 -Module all` again after you extract one.
