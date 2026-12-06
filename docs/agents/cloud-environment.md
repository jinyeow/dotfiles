# Claude Code cloud environments

This is a reference copy of two personal cloud environments for Claude Code cloud sessions:
`dotfiles`, which sessions on this repository run in, and `Factory`, for sessions on any other
repository. The environments' own settings are what run: change them in the environment menu in
the session's title bar (Edit), then update this copy to match. It holds no secrets, and the
environments store none.

## dotfiles

### Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Why |
|---|---|
| `www.powershellgallery.com`, `cdn.powershellgallery.com`, `devopsgallerystorage.blob.core.windows.net` | Pester, PSScriptAnalyzer and Az.Accounts from the PowerShell Gallery |
| `api.openai.com` | Codex with an API key |
| `auth.openai.com`, `chatgpt.com` | Codex signed in with a ChatGPT plan |

### Codex sign-in

The setup script installs Codex, which reviews read-only through `codex exec` when `code-review`
asks for a second opinion. It does not sign Codex in. In a session, run
`codex login --device-auth`, open the address it prints and enter its code. The sign-in is kept in
`~/.codex/auth.json` and ends with the container.

### Setup script

The script runs as root each time a container is built fresh, before Claude Code starts. Each step
warns on failure and the script always exits 0, so a failed step does not stop the session.
`.agents/skills/verify-dotfiles/verify.ps1 doctor` lists what is missing.

```bash
#!/bin/bash
# Tools for the dotfiles repo's CI checks (.agents/skills/verify-dotfiles). Each step warns on failure.
export DEBIAN_FRONTEND=noninteractive
warn() { echo "setup: $1 failed; verify.ps1 doctor will list what is missing" >&2; }
if ! command -v pwsh >/dev/null; then
  { curl -sSfL -o /tmp/ms-prod.deb https://packages.microsoft.com/config/ubuntu/24.04/packages-microsoft-prod.deb \
    && dpkg -i /tmp/ms-prod.deb && apt-get update -qq; } || warn "Microsoft apt repo"
fi
apt-get install -y -qq powershell shellcheck gettext >/dev/null || warn "apt install powershell shellcheck"
pwsh -NoProfile -Command '
  Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
  Install-Module Pester -RequiredVersion 5.9.0 -Scope AllUsers -Force -SkipPublisherCheck
  Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope AllUsers -Force
  Install-Module Az.Accounts -Scope AllUsers -Force' || warn "PowerShell Gallery modules"
# git 2.54+ (CI's config-hook suites) and stylua 2.5.2 from conda-forge, kept off the system PATH.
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
} || warn "conda-forge git and stylua"
# Neovim (CI pins v0.12.6), built from source because GitHub release downloads are blocked here.
# Each dependency tarball is rebuilt with git archive and checked against cmake.deps/deps.txt.
build_nvim() (
  set -euo pipefail
  local tag=$1 prefix=$2 work=$3
  mkdir -p "$work/tarballs"
  src="$work/neovim-$tag"
  [ -d "$src" ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "$tag" https://github.com/neovim/neovim "$src"
  deps="$src/cmake.deps/deps.txt"
  # GitHub names an archive's top folder after the repository's own casing, which the URL may not use.
  declare -A canon=([luajit]=LuaJIT)
  want='^(LIBUV|LUAJIT|UNIBILIUM|LUV|LPEG|LUA_COMPAT53|UTF8PROC|TREESITTER[A-Z_]*)_URL '
  grep -E "$want" "$deps" | while read -r var url; do
    [[ $url == file://* ]] && continue
    name=${var%_URL}; sha=$(grep "^${name}_SHA256 " "$deps" | cut -d' ' -f2)
    out="$work/tarballs/$name.tar.gz"
    if [[ $url =~ ^https://github.com/([^/]+)/([^/]+)/archive/(.+)\.tar\.gz$ ]]; then
      owner=${BASH_REMATCH[1]} repo=${BASH_REMATCH[2]} ref=${BASH_REMATCH[3]}
      dir=${ref#v}; [[ $ref =~ ^v[0-9] ]] || dir=$ref
      g="$work/git/$repo"; rm -rf "$g"; git init -q "$g"
      git -C "$g" fetch -q --depth 1 "https://github.com/$owner/$repo" "$ref"
      git -C "$g" archive --format=tar --prefix="${canon[$repo]:-$repo}-$dir/" FETCH_HEAD | gzip -n > "$out"
    elif [[ $url =~ ^https://github.com/([^/]+)/([^/]+)/raw/([0-9a-f]+)/(.+)$ ]]; then
      owner=${BASH_REMATCH[1]} repo=${BASH_REMATCH[2]} ref=${BASH_REMATCH[3]} file=${BASH_REMATCH[4]}
      g="$work/git/$repo"; rm -rf "$g"; git init -q "$g"
      git -C "$g" fetch -q --depth 1 "https://github.com/$owner/$repo" "$ref"
      git -C "$g" show "FETCH_HEAD:$file" > "$out"
    else
      echo "unhandled URL for $name: $url" >&2; exit 1
    fi
    echo "$sha  $out" | sha256sum -c --quiet || { echo "$name: SHA256 does not match deps.txt" >&2; exit 1; }
    sed -i "s|^${var} .*|${var} file://$out|" "$deps"
    echo "verified $name"
  done
  make -C "$src" -s CMAKE_BUILD_TYPE=Release CMAKE_INSTALL_PREFIX="$prefix" install >"$work/build.log" 2>&1 \
    || { tail -30 "$work/build.log" >&2; exit 1; }
)
if [ ! -x /opt/nvim/bin/nvim ]; then
  build_nvim v0.12.6 /opt/nvim /opt/nvim-build  # a plain call, so set -e holds inside it
  if [ $? -eq 0 ]; then ln -sf /opt/nvim/bin/nvim /usr/local/bin/nvim; rm -rf /opt/nvim-build
  else warn "Neovim build (log: /opt/nvim-build/build.log)"; fi
fi

# Codex CLI for Claude Code second opinions, called read-only with `codex exec`.
npm install -g -q @openai/codex@0.174.0 >/dev/null || warn "Codex CLI"
exit 0
```

## Factory

Choose `Factory` for a cloud session on any repository other than this one. Its setup script
clones this repository's `main` branch into `/opt/dotfiles` and runs `setup.sh -m claude,codex`,
so the session has the factory skills, the `factory-orchestrator` agent, the hooks and
`settings.json` from that branch. It also installs PowerShell, which the hooks run in, and Codex.

### Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Why |
|---|---|
| `api.openai.com` | Codex with an API key |
| `auth.openai.com`, `chatgpt.com` | Codex signed in with a ChatGPT plan |

### Variables

| Variable | Value | Why |
|---|---|---|
| `FACTORY_CLOUD` | `1` | The `startup` SessionStart hook in `claude/settings.json` shows a reminder to run `codex login --device-auth` only when this is `1` and Codex is signed out |

### Codex sign-in

As in `dotfiles`, the setup script installs Codex and does not sign it in. Each session starts in
a fresh container, so the reminder shows at the start of every session until you run
`codex login --device-auth`.

### Setup script

```bash
#!/bin/bash
# The software factory's skills, agents and hooks from jinyeow/dotfiles, for sessions on any repo,
# and the Codex CLI for second opinions. Sign in to Codex in each session: codex login --device-auth
export DEBIAN_FRONTEND=noninteractive PATH="/opt/node22/bin:$PATH"
warn() { echo "setup: $1 failed" >&2; }
if ! command -v pwsh >/dev/null; then
  { curl -sSfL -o /tmp/ms-prod.deb https://packages.microsoft.com/config/ubuntu/24.04/packages-microsoft-prod.deb \
    && dpkg -i /tmp/ms-prod.deb && apt-get update -qq && apt-get install -y -qq powershell >/dev/null; } || warn "PowerShell"
fi
npm install -g -q @openai/codex@0.174.0 >/dev/null || warn "Codex CLI"
if [ -d /opt/dotfiles/.git ]; then git -C /opt/dotfiles pull -q --ff-only || warn "dotfiles pull"
else git clone -q --depth 1 https://github.com/jinyeow/dotfiles /opt/dotfiles || warn "dotfiles clone"; fi
if [ -f /opt/dotfiles/setup.sh ]; then bash /opt/dotfiles/setup.sh -m claude,codex >/dev/null || warn "dotfiles setup"; fi
exit 0
```
