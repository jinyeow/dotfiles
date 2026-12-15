# tmux

Config for [tmux](https://github.com/tmux/tmux) — terminal multiplexer.

## Prerequisites

| Tool | Purpose | Install |
|---|---|---|
| tmux 3.0+ | Terminal multiplexer | system package manager |
| git | Fetches the pinned plugins | system package manager |
| [xsel](http://www.vergenet.net/~conrad/software/xsel/) | Clipboard (Linux X11) | system package manager |

Plugins are fetched automatically on first tmux launch by `plugins.sh`, with no manual
install and no `prefix + I`. See [Plugins](#plugins).

## Files

| File | Installed as | Notes |
|---|---|---|
| `tmux.conf` | `~/.tmux.conf` | Main config |
| `plugins.sh` | Run from the repo | Pinned plugin loader; `tmux.conf` finds it next to the symlink target of `~/.tmux.conf` |
| `tmux_snapshot` | `~/tmux_snapshot` | Saved tmuxline statusline snapshot |

## Key settings

- `prefix` — default `Ctrl+b`
- Windows and panes numbered from 1 (matches keyboard order)
- Mouse enabled
- True colour for any outer terminal (`terminal-overrides ",*:Tc"`)
- Vi mode for copy and status keys
- 50,000 line scrollback history
- Renumber windows automatically on close

## Key bindings

| Binding | Action |
|---|---|
| `prefix + r` | Reload `tmux.conf` |
| `prefix + h/j/k/l` | Select pane (vim directions) |
| `prefix + H/J/K/L` | Resize pane (vim directions) |
| `prefix + C-h/C-l` | Previous / next window |
| `prefix + C-p/C-n` | Previous / next window (alternate) |
| `prefix + %` / `prefix + "` | Split in current directory |
| `M-1..9`, `M-0` | Jump to window 1-9, 10 (no prefix) |
| `C-h/j/k/l` | Navigate panes (vim-tmux-navigator aware) |
| `C-M-l` | Clear screen (since `C-l` is used for pane nav) |
| `prefix + v` | Begin copy selection (vi mode) |
| `prefix + y` | Copy to clipboard via xsel |
| `prefix + ?` | Fuzzy search pane history (fuzzback) |

## Plugins

No TPM. TPM clones each plugin at the tip of its default branch (its `#ref` suffix takes a
branch or tag, not a commit), so an install or `prefix + U` runs whatever upstream pushed
last. Instead, `plugins.sh` fetches each plugin into `~/.tmux/plugins/<name>` at a reviewed
**commit SHA**, verifies the checkout, and runs its `*.tmux` entry point. A plugin that
cannot be fetched is skipped with a tmux message. Existing TPM clones in `~/.tmux/plugins/`
are reused and moved to the pinned commit; `~/.tmux/plugins/tpm` is no longer used and can be
deleted.

To bump a plugin, review the upstream diff, change its SHA in `plugins.sh`, and reload
(`prefix + r`).

| Plugin | Purpose |
|---|---|
| tmux-sensible | Sane defaults |
| tmux-resurrect | Save and restore sessions across restart |
| tmux-sidebar | Directory tree sidebar |
| tmux-fuzzback | Fuzzy search scrollback history |
| tmux-fuzzywuzzy | Fuzzy session/window/pane switching |
| tmux-better-mouse-mode | Improved mouse scrolling |
| catppuccin/tmux | Theme (mocha flavor, v2.3.2) |
| tmux-continuum | Auto-save sessions; auto-restore on start (loaded after the theme so its status-right hook survives) |

`eemed/tmux-picker` was dropped: its GitHub repository no longer exists.

## Install

```sh
./setup.sh -m tmux   # Linux / WSL only
```

Not applicable on Windows directly: use WSL or psmux instead. Plugins install
themselves on the next tmux start.
