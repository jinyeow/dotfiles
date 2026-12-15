# dotfiles cloud environment

This folder records the `dotfiles` Claude Code cloud environment so it can be rebuilt. The
environment's own settings are what run: change them in the environment menu in the session's
title bar (Edit), then update this folder to match. It holds no secrets, and the environment stores
none.

Cloud sessions on this repository run in it. Its setup script installs the tools for the repo's CI
checks, gitleaks for `to-pullrequest`'s evidence scan, and Codex.

## Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Why |
|---|---|
| `www.powershellgallery.com`, `cdn.powershellgallery.com`, `devopsgallerystorage.blob.core.windows.net` | Pester, PSScriptAnalyzer and Az.Accounts from the PowerShell Gallery |
| `api.openai.com` | Codex with an API key |
| `auth.openai.com`, `chatgpt.com` | Codex signed in with a ChatGPT plan |

## Codex sign-in

The setup script installs Codex, which reviews read-only through `codex exec` when `code-review`
asks for a second opinion. It does not sign Codex in. In a session, run
`codex login --device-auth`, open the address it prints and enter its code. The sign-in is kept in
`~/.codex/auth.json` and ends with the container.

## Setup script

The steps are in [`setup.sh`](setup.sh). The environment stores a bootstrap that runs it from the
session's checkout, so a change to `setup.sh` takes effect in the next new container on the branch
the session checks out. The script runs as root before Claude Code starts. Each step warns on
failure and the script always exits 0, so a failed step does not stop the session.
`.agents/skills/verify-dotfiles/verify.ps1 doctor` lists what is missing.

The stored bootstrap:

```bash
#!/bin/bash
# Runs claude/cloud/environments/dotfiles/setup.sh from the session's dotfiles checkout.
if [ -f dotfiles/claude/cloud/environments/dotfiles/setup.sh ]; then bash dotfiles/claude/cloud/environments/dotfiles/setup.sh
else echo "setup: dotfiles/claude/cloud/environments/dotfiles/setup.sh not found" >&2; fi
exit 0
```
