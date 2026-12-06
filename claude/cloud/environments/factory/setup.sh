#!/bin/bash
# The Factory cloud environment: the software factory's skills, agents and hooks from this repo,
# for sessions on any repo, and the Codex CLI for second opinions. Its bootstrap clones main into
# /opt/dotfiles and runs this file. Each step warns on failure, and the script exits 0.
export DEBIAN_FRONTEND=noninteractive PATH="/opt/node22/bin:$PATH"
dotfiles="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
warn() { echo "setup: $1 failed" >&2; }
if ! command -v pwsh >/dev/null; then
  { curl -sSfL -o /tmp/ms-prod.deb https://packages.microsoft.com/config/ubuntu/24.04/packages-microsoft-prod.deb \
    && dpkg -i /tmp/ms-prod.deb && apt-get update -qq && apt-get install -y -qq powershell >/dev/null; } || warn "PowerShell"
fi
npm install -g -q @openai/codex@0.174.0 >/dev/null || warn "Codex CLI"
bash "$dotfiles/setup.sh" -m claude,codex >/dev/null || warn "dotfiles setup"
exit 0
