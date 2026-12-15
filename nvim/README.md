# nvim

Modular Neovim configuration targeting Neovim 0.12+ using the built-in package
manager (`vim.pack`) and native LSP API (`vim.lsp.config` / `vim.lsp.enable`).

## Prerequisites

| Tool | Purpose | Install |
|---|---|---|
| Neovim 0.12+ | Editor | `winget install Neovim.Neovim` / system package manager |
| Git | Plugin auto-install | — |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | fzf-lua live grep | `winget install BurntSushi.ripgrep.GNU` |
| A [Nerd Font](https://www.nerdfonts.com/) | Diagnostic and gitsigns icons | — |
| [tree-sitter CLI](https://github.com/tree-sitter/tree-sitter) | Compiles nvim-treesitter (`main`) parsers via `tree-sitter build` | `winget install tree-sitter.tree-sitter-cli` |
| [Zig](https://ziglang.org/) | The C compiler for Treesitter parsers (via the `nvim/zigcc.cmd` shim), orgmode's org grammar, and the offline installer | `winget install zig.zig` |
| .NET SDK + roslyn-language-server | C# LSP (optional, only if editing C#) | `dotnet tool install -g roslyn-language-server --prerelease` |

## Structure

```
nvim/
├── init.lua
├── Install-NvimPluginsOffline.ps1  # set up without github.com (see Offline install)
├── language-servers.json  # servers, installers and hosts (offline install, setup.ps1)
├── offline/           # the offline install steps
├── install.sh         # standalone Linux installer (legacy)
├── install.ps1        # standalone Windows installer (legacy)
├── install.py         # standalone cross-platform installer (legacy)
├── after/ftplugin/
│   ├── azure-pipelines.lua  # yaml-style comment/indent options for azure-pipelines buffers
│   ├── cs.lua         # buffer-local C# test/run/build + inlay-hint toggle
│   └── ps1.lua        # buffer-local PowerShell debug keymaps (nvim-dap)
├── queries/powershell/
│   └── context.scm    # nvim-treesitter-context headers for PowerShell (the plugin has none)
└── lua/config/
    ├── performance.lua
    ├── user.lua
    ├── plugins.lua
    ├── options.lua
    ├── keymaps.lua
    ├── autocmds.lua
    ├── treesitter.lua
    ├── autopairs.lua
    ├── orgmode.lua    # agenda + capture templates (task / PBI / journal)
    ├── lsp.lua
    ├── dap.lua        # PowerShell debugging via PSES (DebugServiceOnly + pipe)
    ├── gitsigns.lua
    ├── ui.lua
    └── statusline.lua # statusline, winbar, tabline (see Bars)
```

Load order: `performance` → `user` → `plugins` → `options` → `keymaps` →
`autocmds` → `treesitter` → `autopairs` → `orgmode` → `lsp` → `dap` → `gitsigns` →
`diffview` → `ui` → `statusline`

## Install

```powershell
# Windows
.\setup.ps1 -Module neovim

# Linux / WSL
./setup.sh -m neovim
```

The standalone scripts (`install.sh`, `install.ps1`, `install.py`) in this
directory are kept for backward compatibility.

### Offline install (`github.com` blocked)

`vim.pack` installs plugins by cloning from `github.com`. Where that host is
blocked but `codeload.github.com` (the ZIP host) is reachable, run this **on the
blocked machine**, after the dotfiles are present:

```powershell
.\Install-NvimPluginsOffline.ps1                  # every step; add -Verbose for nvim's output
.\Install-NvimPluginsOffline.ps1 -Step parsers    # one step
```

Each step is a small script under `offline/` that can also run alone. No step
touches `github.com`, and every `nvim` call runs without the user config.

| Step | Script | Source of truth | Fetched from |
|---|---|---|---|
| `plugins` | `Install-NvimPlugins.ps1` | `nvim-pack-lock.json` | codeload ZIP → `<data>/site/pack/core/opt/<name>` |
| `parsers` | `Install-NvimParsers.ps1` | `treesitter.lua`'s parser list; url and revision from nvim-treesitter's `parsers.lua` | codeload → built by nvim-treesitter with `tree-sitter build` |
| `org` | `Install-NvimOrgGrammar.ps1` | the version pinned in orgmode's `install.lua` | codeload → built by orgmode |
| `servers` | `Install-NvimServers.ps1` | `language-servers.json` | each server's own host, when it answers |
| `tools` | `Test-NvimTools.ps1` | the script's list | nothing: it reports what is on PATH and how to get the rest |

The org grammar is a separate step because orgmode bypasses nvim-treesitter and
clones its own grammar. The parser step needs the tree-sitter CLI and a C
compiler; on Windows it points `CC` at `zigcc.cmd`, as `treesitter.lua` does.
The `servers` step installs the Volta and .NET tool servers when Volta or
`dotnet` is on PATH and the server's host answers, and prints how to get the
servers that come from GitHub releases.

`-ArchiveRoot` takes a folder in place of codeload, laid out as
`<owner>/<repo>/zip/<rev>`, for ZIPs downloaded on another machine.

Rev-aware and idempotent: re-run after a lockfile change to update; anything
already current is skipped.

### Backup behaviour

`setup.sh` backs up an existing config before installing:
```
~/.config/nvim.bak.20250521_143000
```

On Windows, `setup.ps1` copies the config to `~/.config/nvim` with
`hearth apply --backup`, which keeps a copy of each file it replaces under hearth's State
folder. Re-run `setup.ps1 -Module neovim` after editing the config in the repo.

## First launch

Neovim clones all plugins automatically on first launch. Treesitter parsers
download in the background. Expect a slower first startup.

## Profiles

| Profile | What loads | How to set |
|---|---|---|
| `full` (default) | Plugins, LSP, treesitter, catppuccin | `$env:NVIM_PROFILE = 'full'` |
| `minimal` | Options, keymaps, autocmds only | `NVIM_PROFILE=minimal nvim` |

Minimal mode is useful on machines where you can't install plugins, or for
quick edits where full startup cost isn't worth it.

## User config

`lua/config/user.lua` is tracked and holds the defaults and helpers that every machine
shares. It finds the PowerShellEditorServices bundle by itself. Do not put
machine-specific values in it:

```lua
_G.user_config = {
  profile          = vim.env.NVIM_PROFILE or 'full',
  pwsh_bundle_path = '', -- path to PowerShellEditorServices bundle
  sunrise_hour     = 6,
  sunset_hour      = 18,
}
```

LSP servers with empty paths are silently skipped.

### Machine-specific settings (`lua/user.lua`)

Put settings for one machine in `lua/user.lua`. Git ignores this file. `init.lua` loads
it after `config.user` when it exists, so it can change a default, for example
`_G.user_config.pwsh_bundle_path = 'D:/tools/PowerShellEditorServices'`. Keep the
helpers in `config.user` as they are.

`vim.g.pwsh_otbs_roots` lists path prefixes. When the `powershell_es` root directory
is under one of them, PSES formats with the `OTBS` preset. Everywhere else it uses
`Allman`. Matching ignores case and treats `\` and `/` the same. Without the list,
every root uses `Allman`.

```lua
-- nvim/lua/user.lua
vim.g.pwsh_otbs_roots = { 'E:/WorkOrg' }
```

The other PSES formatting settings in `lsp.lua` match the VS Code settings
(`pipelineIndentationStyle`, `useCorrectCasing`, `useConstantStrings`,
`trimWhitespaceAroundPipe`, `whitespaceBetweenParameters`,
`avoidSemicolonsAsLineTerminators`, `autoCorrectAliases`).

## Colorscheme

Theme is chosen automatically from the OS dark/light mode setting:

| OS | Detection |
|---|---|
| Windows | Registry `AppsUseLightTheme` |
| macOS | `defaults read -g AppleInterfaceStyle` |
| GNOME | `gsettings get … color-scheme` |
| KDE | `kreadconfig5 --key ColorScheme` |

Falls back to sunrise/sunset window if detection fails.

| Profile | Dark | Light |
|---|---|---|
| full | catppuccin-mocha | catppuccin-latte |
| minimal | habamax (built-in) | lunaperche (built-in) |

## Bars

`lua/config/statusline.lua` replaces the default statusline, winbar, and tabline with
native Lua bars. It loads in both profiles, after `ui` so its highlights derive from the
active colorscheme (re-derived on `ColorScheme`).

```text
winbar:     ~/dotfiles/main [win]                                                  2/7
statusline: N  main +1 ~1 │ README.md [+]                       E1 W2 lua_ls CRLF 1:1 0%
tabline:    01 README.md  02 AGENTS.md  03 [No Name]
```

| Bar | Shows |
|---|---|
| Winbar (per window) | Working directory (`~`-shortened, `[win]` after `:lcd`, `[tab]` after `:tcd`); current buffer's position among listed buffers (`-/N` when unlisted) |
| Statusline (per window, `laststatus=2`) | Mode initial in a mode-coloured block (current window only; other windows start with a space); git branch with gitsigns `+a ~c -r` counts and a `│` separator (omitted outside git); file path relative to the window's directory (full path outside it or for the directory itself; URI-style names such as `oil://` and `term://` as they are) with `[+]` / `[RO]` (`[RO]` for `readonly`, or for a non-modifiable normal buffer, so terminals show none); then diagnostic counts, LSP client names, `CRLF` for `dos` files, a non-UTF-8 encoding, and `line:col percent` |
| Tabline (two or more tabs) | `NN name` per tab, clickable; `NN` is the number for `{N}gt` |

The branch comes from gitsigns when it has attached. Otherwise (and always in the
minimal profile) one async `git -C <dir> rev-parse --abbrev-ref HEAD` runs per
directory. For a file buffer the directory is the file's own, so a file from another
repository shows that repository's branch. Other buffers use the window's working
directory. Results are cached until `DirChanged` or `FocusGained`, and a lookup that was
in flight at that point is discarded. When `git` finds no repository and the directory is
inside a jj workspace (a non-colocated one has no `.git`), one async
`jj log -r 'heads(::@ & bookmarks())' -T 'bookmarks.join(",")'` runs instead and shows the
closest bookmark, as the PowerShell prompt does. It is cached the same way. Without a
`.jj` directory, jj never runs, and a missing jj binary is not tried again. No shell command
runs on a redraw. When `git` is
not on `PATH` at startup, no fallback branch shows and one warning appears per session.
In a narrow window the file name truncates first.

Neovim draws each bar part on top of its bar's highlight group (`StatusLine`,
`StatusLineNC`, `WinBar`, `WinBarNC`). Each part therefore sets only its text colour and
keeps the bar's background, with one group per bar (`StlDim`, `StlNCDim`, `WbDim`,
`WbNCDim`, ...). For a bar with `reverse`, the part sets the background instead, which
the reverse draws as the text colour.

`tests/nvim-statusline.Tests.ps1` renders the bars in headless Neovim (`--clean`, this
module only) and asserts the text; it needs `nvim` on `PATH`.

## Plugins

| Plugin | Purpose |
|---|---|
| nvim-treesitter | Syntax highlighting and text objects (pinned to `main` for Neovim 0.12+; builds parsers via the tree-sitter CLI + the `zigcc.cmd` zig shim, with concurrent builds capped by CPU count and free memory) |
| nvim-treesitter-textobjects | Function/class text objects (pinned to `main`) |
| nvim-treesitter-context | Keeps the enclosing function, class and block headers at the top of the window, at most three lines (set up in `treesitter.lua`). PowerShell uses this config's `queries/powershell/context.scm` |
| fzf-lua | Fuzzy finding (files, grep, buffers, LSP symbols); needs the fzf binary on PATH, not a vim plugin |
| vim-fugitive | Git command wrapper |
| nvim-surround | Surround text objects |
| oil.nvim | File explorer (edit the filesystem like a buffer; replaces netrw) |
| oil-git-status.nvim | Per-file git status in oil's sign columns |
| aerial.nvim | Symbol outline / code navigation |
| catppuccin | Colour scheme |
| nvim-lspconfig | LSP server definitions |
| roslyn.nvim | C# / .NET LSP (Roslyn; needs `dotnet` on PATH) |
| schemastore.nvim | JSON/YAML schema catalogue |
| gitsigns.nvim | In-buffer git signs and hunk actions |
| render-markdown.nvim | In-buffer markdown rendering |
| orgmode | Org-mode: agenda + capture. Compiles its **own** `tree-sitter-org` grammar (needs Zig) — independent of nvim-treesitter, so `org` must stay out of its `ensure_installed` |
| nvim-dap | Debug client; PowerShell adapter via PSES (needs `pwsh_bundle_path` in user.lua) |
| nvim.undotree | Undo-tree viewer that ships with Neovim 0.12 (`:packadd nvim.undotree`, no download) |

### Lockfile behaviour

`vim.pack` reconciles `nvim-pack-lock.json` against the installed tree in
`<data>/site/pack/core/opt/`. It does not treat the lockfile as a fixed pin.

- A plugin directory in `opt/` that is missing from the spec gets added back to
  the lockfile on the next launch. To remove a plugin, delete its spec and run
  `vim.pack.del({'<name>'})`.
- `vim.pack.update(nil, {force=true})` moves every pinned rev. To install
  missing plugins and keep the other revs, run `nvim --headless +qa`.
- A newly written `src` uses the `git@github.com:` form, because the
  `url."git@github.com:".insteadOf` rewrite in `git/gitconfig` changes the
  clone's remote. Change it back to `https://` by hand. The offline installer
  builds codeload URLs from `src` and fails on the `git@` form.
- Regeneration re-quotes `"version": "main"` to `"'main'"`. Revert that by hand.
- Both dotfiles clones share one `nvim-data`. If you delete a plugin directory
  that the other clone still specifies, its next launch reinstalls the plugin
  and changes its lockfile. When that conflicts on `git pull --ff-only`, discard
  the local side.

## LSP servers

| Server | Language | Provisioned by |
|---|---|---|
| jsonls | JSON | `setup.ps1/setup.sh -Module langservers` |
| yamlls | YAML | `setup.ps1/setup.sh -Module langservers` |
| azure_pipelines_ls | Azure Pipelines YAML | `setup.ps1/setup.sh -Module langservers` |
| bashls | Bash and sh (`bash-language-server`; shellcheck diagnostics need `shellcheck` on PATH) | `setup.ps1/setup.sh -Module langservers` |
| marksman | Markdown | Elsewhere (install manually / via package manager) |
| lua_ls | Lua | Elsewhere (`lua-language-server`) |
| bicep | Bicep (`bicep-ls`) | `setup.ps1 -Module biceptools` (Windows) |
| powershell_es | PowerShell (requires `pwsh_bundle_path` in user.lua) | Elsewhere |
| roslyn | C# / .NET (auto-enabled when `dotnet` is on PATH) | `dotnet tool install -g roslyn-language-server --prerelease` |

`language-servers.json` lists these servers with their installer and download host.
`setup.ps1`'s `langservers` and `biceptools` modules and the offline installer read it;
`setup.sh` keeps its own copy of the Volta list, and a Pester test keeps the two equal.

The first three are provisioned by the `langservers` installer module, which
installs them as npm packages through Volta (`vscode-langservers-extracted` supplies the JSON
server; the YAML and Azure Pipelines servers are their own packages). The same module installs
`bash-language-server`. The server runs shellcheck on `sh` and `bash` buffers when `shellcheck`
is on PATH: `koalaman.shellcheck` in `winget/packages.json` on Windows, the distribution's
`shellcheck` package on Linux. The Bicep server is provisioned on Windows by the `biceptools`
module (`Azure.Bicep.LangServer` dotnet global tool, providing `bicep-ls`).

`lsp.lua` calls `vim.lsp.enable` for these servers without first checking `PATH`. Neovim
checks the command when a buffer of a matching filetype opens, and skips a server that is
not installed: it logs the error to `lsp.log`. The
buffer then has Treesitter only. A `vim.fn.executable()` check at startup scans every `PATH`
entry for every `PATHEXT` extension when the tool is missing, which cost about 40 ms per
server on Windows. `roslyn` is the exception, still gated on `dotnet` because its plugin
`setup()` runs at startup. `powershell_es` is gated on `pwsh_bundle_path` in `user.lua`.

`bicep-ls` 0.46.1 through 0.49.2: the `initialize` response omits `hoverProvider`,
`definitionProvider`, and `documentFormattingProvider` even though it answers those methods
correctly when queried directly, so the bicep config's `on_init` patches
`client.server_capabilities` to restore `K`/`gd`/format dispatch (dotfiles#157); drop the patch
once an upstream release advertises them.

`powershell_es` and the PowerShell debug adapter start `pwsh` through
`user_config.pwsh_exe()` in `user.lua`. winget installs PowerShell 7.7 as an MSIX package. That
package puts only an app-execution-alias stub on PATH, and `vim.fn.executable()` and `jobstart()`
reject the stub. When `pwsh` fails `executable()`, `pwsh_exe()` asks pwsh for its real path once
(`[Environment]::ProcessPath`) and caches it. The lookup runs when a PowerShell server starts,
not at Neovim startup. Both pass the bundle and log paths to `Start-EditorServices.ps1` as
separate `-File` arguments, so a quote or space in a path reaches the script unchanged.
When `powershell_es` attaches, it is sent one empty `workspace/symbol` request after 3
seconds to build the workspace index for cross-file `gd`. The delay is fixed because PSES
reports no progress or readiness event for that load.

## Completion

Neovim 0.12's built-in completion, no plugin. `completeopt` is
`menu,menuone,noselect,fuzzy,popup`: fuzzy matching, plus a popup with the selected item's
details. In a buffer with an LSP server that supports completion, `vim.lsp.completion`
opens the menu when you type one of the server's trigger characters (such as `.`), and
`<C-x><C-o>` asks the server at any point. Every other buffer uses `autocomplete`, which
completes from the `complete` sources (buffers, tags) as you type. `lsp.lua` turns
`autocomplete` off in a buffer where LSP completion starts, so the two never open competing
menus, and turns it back on when the last completion server detaches.

## Filetype detection

Neovim core detects `*.bicep` as `bicep` and `*.bicepparam` as `bicep-params`. `autocmds.lua` adds, through `vim.filetype.add` (so `vim.filetype.match` and `:checkhealth` know the filetype):

| Pattern | Filetype |
|---|---|
| `azure-pipelines.yml` / `.yaml`, `*.azure-pipelines.yml` / `.yaml` | `azure-pipelines` |

The `azure-pipelines` filetype has no Treesitter grammar of its own, so `autocmds.lua` registers it against the `yaml` parser (`vim.treesitter.language.register('yaml', 'azure-pipelines')`) — highlighting and indent fall back to YAML while `azure_pipelines_ls` still attaches exclusively via the dedicated filetype. Neovim's yaml ftplugin does not run for it either, so `after/ftplugin/azure-pipelines.lua` sets the same comment and two-space indent options. The `bicep-params` filetype similarly has no grammar of its own and is registered against the `bicep` parser — a partial fallback rather than a lossless one: `using` parses clean, but `param x = value` assignments hit grammar errors and mis-highlight (indent still works).

## Key mappings

`<leader>` = `Space` (mapped to `<Nop>` on its own so a stray Space does nothing), `<localleader>` = `\`

`timeoutlen` is `1000` (Neovim's default) — there is no which-key popup whose latency a shorter value would improve. No leader mapping is a prefix of a longer one (apart from the bare `<Space>` `<Nop>` itself, which does nothing), so leader sequences are never delayed by the full timeout. Plugin operator mappings where a short form *is* a prefix of a longer one — `gc`/`gcc`, `ys`/`yss`, `yS`/`ySS` — wait the full second only if you pause mid-sequence; typing the motion resolves them immediately. `ttimeoutlen` stays at `10` so `<Esc>` remains instant.

### General

| Key | Action |
|---|---|
| `-` | File explorer (oil; `-` again goes up a dir) |
| `<Esc>` | Clear search highlight |
| `<C-h/j/k/l>` | Window navigation |
| `<S-h>` / `<S-l>` | Previous / next buffer |
| `<C-Up/Down>` | Resize window height |
| `<C-Left/Right>` | Resize window width |

### Editing

| Key | Action |
|---|---|
| `Y` | Yank to end of line |
| `0` | First non-blank character |
| `jj` | Exit insert mode |
| `J` / `K` (visual) | Move lines down / up |
| `<` / `>` (visual) | Indent and stay in visual mode |
| `van` | Built-in: select the Treesitter node at the cursor (`:h v_an`) |
| `grn` / `grm` (visual) | Expand to the parent / shrink to the child Treesitter node |
| `P` (visual) | Built-in: paste without clobbering the unnamed register (`:h v_P`) |
| `<C-d>` / `<C-u>` | Scroll half-page, cursor centred |
| `n` / `N` | Next/prev search result, centred |
| `/` | Search in very magic mode |
| `#!!` (insert abbrev) | Expand to `#!/usr/bin/env <filetype>` |
| `:h <topic>` | Help in vertical split |

### fzf-lua (full profile only)

| Key | Action |
|---|---|
| `<leader>ff` | Find files |
| `<leader>fg` | Grep in files |
| `<leader>fb` | Find buffers |
| `<leader>fc` | Find commands |
| `<leader>fl` | Find lines |
| `<leader>fs` | Find LSP symbols (document) |
| `<leader>fS` | Find LSP symbols (workspace) |
| `<leader>fr` | Find recent files (MRU) |
| `<leader>fR` | Find recent files (cwd only) |
| `<leader>a` | Toggle symbol outline (aerial) |
| `<leader>u` | Toggle the built-in undo tree (`:Undotree`) |

### LSP (when attached)

| Key | Action |
|---|---|
| `gd` | Go to definition |
| `gD` | Go to declaration |
| `grr` | Go to references (0.11 built-in) |
| `gri` | Go to implementation (0.11 built-in) |
| `grn` | Rename symbol (0.11 built-in) |
| `gra` | Code action (0.11 built-in) |
| `K` | Hover docs (0.11 built-in) |
| `<leader>rn` | Rename symbol (alias) |
| `<leader>ca` | Code action (alias) |
| `<leader>d` | Diagnostics float |
| `[d` / `]d` | Previous / next diagnostic (0.11 built-in) |

### C# / .NET (in `.cs` buffers)

| Key | Action |
|---|---|
| `<leader>nt` | `dotnet test` in a terminal split |
| `<leader>nr` | `dotnet run` in a terminal split |
| `<leader>nb` | `dotnet build` in a terminal split |
| `<leader>th` | Toggle LSP inlay hints |
| `<leader>A` | Alternate source ⇄ test file (also in `.ps1` buffers) |

### PowerShell debug (in `.ps1` buffers, needs `pwsh_bundle_path`)

| Key | Action |
|---|---|
| `<F5>` | Start / continue |
| `<F10>` | Step over |
| `<F11>` / `<S-F11>` | Step into / out |
| `<S-F5>` | Terminate |
| `<leader>b` / `<leader>B` | Toggle / conditional breakpoint |
| `<leader>nr` | Toggle DAP REPL |
| `<leader>e` | Evaluate expression under cursor / selection (built-in float) |

### Org (full profile only)

Files live in `~/org/` — `inbox.org` (default notes), `work.org`, `journal.org`;
the agenda globs `~/org/**/*` (top-level *and* nested; non-org files are ignored).

The keys below are what this config's setup adds up to; for the full default keymap
(clock, dates, links, structure, agenda, text objects) see
[`docs/orgmode-cheatsheet.md`](https://github.com/jinyeow/dotfiles/blob/main/docs/orgmode-cheatsheet.md).

| Key | Action |
|---|---|
| `<leader>oa` | Open agenda |
| `<leader>oc` | Capture (then pick a template) |
| `<C-c>` | Finalise the capture (in the capture buffer) |
| `<leader>ok` | Abort the capture |
| `g?` | Help popup — context-aware (org buffer, agenda, capture, src edit) |

| Template | Key | Lands in |
|---|---|---|
| Task | `t` | `~/org/inbox.org` |
| PBI — prompts for id + title, seeds `Read acceptance criteria` / `Implement` / `PR + review` child TODOs | `p` | `~/org/work.org`, under a `* PBIs` headline |
| Journal | `j` | `~/org/journal.org`, in a year → month → day datetree |

TODO keywords are `TODO` / `NEXT` / `WAIT` → `DONE`, and `DONE` is timestamped
(`org_log_done = 'time'`).

**Setup:** `~/org/` must exist, and `work.org` must already contain a top-level
`* PBIs` headline — orgmode errors (`Refile headline "PBIs" does not exist`)
rather than creating a missing refile target.

### Fugitive (full profile only)

| Key | Action |
|---|---|
| `<leader>gs` | Git status |
| `<leader>gc` | Git commit |
| `<leader>gp` | Git push |
| `<leader>gl` | Git log |
| `<leader>gd` | Git diff |
| `<leader>gb` | Git blame |

### Gitsigns (full profile only)

| Key | Action |
|---|---|
| `]h` / `[h` | Next / prev hunk |
| `<leader>hs` | Stage hunk; on a staged hunk, unstage it |
| `<leader>hr` | Reset hunk |
| `<leader>hS` | Stage buffer |
| `<leader>hR` | Reset buffer |
| `<leader>hp` | Preview hunk |
| `<leader>hb` | Blame line |
| `<leader>tb` | Toggle inline blame |
| `<leader>hd` | Diff this |
| `ih` | Hunk text object |

### nvim-surround (default keymaps)

| Key | Action |
|---|---|
| `ys{motion}{char}` | Add surrounding around motion |
| `yss{char}` | Add surrounding around the line |
| `ds{char}` | Delete surrounding |
| `cs{target}{replacement}` | Change surrounding |
| `S{char}` (visual) | Add surrounding around selection |
