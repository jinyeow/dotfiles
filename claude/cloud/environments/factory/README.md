# Factory cloud environment

This folder records the `Factory` Claude Code cloud environment so it can be rebuilt. The
environment's own settings are what run: change them in the environment menu in the session's
title bar (Edit), then update this folder to match. It holds no secrets, and the environment stores
none.

Choose it for a cloud session on any repository other than this one. Its setup script installs
the factory skills, the `factory-orchestrator` agent, the hooks and `settings.json` from this
repository's `main` branch, with PowerShell, which the hooks run in, and Codex. It also installs
the Azure CLI and the Bicep CLI for Azure infrastructure repositories.

## Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Why |
|---|---|
| `api.openai.com` | Codex with an API key |
| `auth.openai.com`, `chatgpt.com` | Codex signed in with a ChatGPT plan |
| `www.powershellgallery.com`, `cdn.powershellgallery.com` | PSScriptAnalyzer from the PowerShell Gallery |
| `aka.ms`, `azurecliprod.blob.core.windows.net` | The Azure CLI install script |
| `azcliextensionsync.blob.core.windows.net`, `azcliprod.blob.core.windows.net` | The Azure CLI extension index and the `azure-devops` extension |
| `prices.azure.com`, `docs.github.com` | Azure pricing and GitHub documentation |
| `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `tmaproduction.blob.core.windows.net` | Allowed in the environment. The reason is not recorded |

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
once it is on `main`. The bootstrap then runs steps of its own: the .NET 10 SDK for `hearth`,
bubblewrap and socat for the Claude Code sandbox, git and stylua from conda-forge,
PSScriptAnalyzer, and the Azure CLI with this repository's `bicep` and `azurecli` setup modules.
The script runs as root before Claude Code starts. Each step warns on failure and the script
always exits 0.

The stored bootstrap:

```bash
#!/bin/bash
# Clones jinyeow/dotfiles main into /opt/dotfiles and runs claude/cloud/environments/factory/setup.sh.
if [ -d /opt/dotfiles/.git ]; then git -C /opt/dotfiles pull -q --ff-only || echo "setup: dotfiles pull failed" >&2
else git clone -q --depth 1 https://github.com/jinyeow/dotfiles /opt/dotfiles || echo "setup: dotfiles clone failed" >&2; fi
if [ -f /opt/dotfiles/claude/cloud/environments/factory/setup.sh ]; then bash /opt/dotfiles/claude/cloud/environments/factory/setup.sh
else echo "setup: claude/cloud/environments/factory/setup.sh not found" >&2; fi
# hearth needs the .NET 10 SDK; Ubuntu's archive ships it.
if [ -d hearth ]; then (apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq dotnet-sdk-10.0) || echo "setup: dotnet-sdk-10.0 install failed" >&2; fi
# The Claude Code sandbox needs bubblewrap and socat; the factory evals rely on it.
(apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq bubblewrap socat) || echo "setup: bubblewrap and socat install failed" >&2
# git 2.54+ and stylua 2.5.2 from conda-forge into /opt/factory-tools, which dotfiles' verify.ps1 uses.
{ python3 -m venv /opt/factory-tools-venv && /opt/factory-tools-venv/bin/pip install -q py-rattler \
  && /opt/factory-tools-venv/bin/python -I - <<'PY'
import asyncio
from rattler import solve, install, VirtualPackage
async def main():
    records = await solve(sources=["conda-forge"], specs=["git>=2.54", "stylua=2.5.2"],
                          platforms=["linux-64", "noarch"], virtual_packages=VirtualPackage.detect())
    await install(records, target_prefix="/opt/factory-tools", show_progress=False)
asyncio.run(main())
PY
} || echo "setup: conda-forge git and stylua install failed" >&2
# PSScriptAnalyzer for PowerShell lint, from www. and cdn.powershellgallery.com.
if command -v pwsh >/dev/null; then
  pwsh -NoProfile -Command \
    'Install-PSResource -Name PSScriptAnalyzer -Repository PSGallery -TrustRepository -Scope CurrentUser -Reinstall -ErrorAction Stop' \
    || echo "setup: PSScriptAnalyzer install failed" >&2
fi
# Azure CLI (Microsoft's Debian/Ubuntu installer), then the dotfiles bicep and azurecli modules:
# the pinned Bicep CLI in ~/.local/bin, az's azure-devops extension and bicep.use_binary_from_path.
if ! command -v az >/dev/null; then
  { curl -sSfL https://aka.ms/InstallAzureCLIDeb | bash >/dev/null; } || echo "setup: Azure CLI install failed" >&2
fi
bash /opt/dotfiles/setup.sh -m bicep,azurecli >/dev/null || echo "setup: dotfiles bicep and azurecli modules failed" >&2
exit 0
```
