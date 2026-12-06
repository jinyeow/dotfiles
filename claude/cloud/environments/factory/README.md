# Factory cloud environment

This folder records the `Factory` Claude Code cloud environment so it can be rebuilt. The
environment's own settings are what run: change them in the environment menu in the session's
title bar (Edit), then update this folder to match. It holds no secrets, and the environment stores
none.

Choose it for a cloud session on any repository other than this one. Its setup script installs
the factory skills, the `factory-orchestrator` agent, the hooks and `settings.json` from this
repository's `main` branch, with PowerShell, which the hooks run in, and Codex.

## Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Why |
|---|---|
| `api.openai.com` | Codex with an API key |
| `auth.openai.com`, `chatgpt.com` | Codex signed in with a ChatGPT plan |

## Variables

| Variable | Value | Why |
|---|---|---|
| `FACTORY_CLOUD` | `1` | The `startup` SessionStart hook in `claude/settings.json` shows a reminder to run `codex login --device-auth` only when this is `1` and Codex is signed out |

## Codex sign-in

The setup script installs Codex and does not sign it in. Each session starts in a fresh
container, so the reminder shows at the start of every session until you run
`codex login --device-auth`.

## Setup script

The steps are in [`setup.sh`](setup.sh). The environment stores a bootstrap that clones `main`
into `/opt/dotfiles` and runs it, so a change to `setup.sh` takes effect in the next new container
once it is on `main`. The script runs as root before Claude Code starts. Each step warns on failure
and the script always exits 0.

The stored bootstrap:

```bash
#!/bin/bash
# Clones jinyeow/dotfiles main into /opt/dotfiles and runs claude/cloud/environments/factory/setup.sh.
if [ -d /opt/dotfiles/.git ]; then git -C /opt/dotfiles pull -q --ff-only || echo "setup: dotfiles pull failed" >&2
else git clone -q --depth 1 https://github.com/jinyeow/dotfiles /opt/dotfiles || echo "setup: dotfiles clone failed" >&2; fi
if [ -f /opt/dotfiles/claude/cloud/environments/factory/setup.sh ]; then bash /opt/dotfiles/claude/cloud/environments/factory/setup.sh
else echo "setup: claude/cloud/environments/factory/setup.sh not found" >&2; fi
exit 0
```
