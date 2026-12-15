#!/usr/bin/env bash
# Pinned tmux plugin loader, run from tmux.conf in place of TPM, whose `#ref` suffix takes
# a branch or tag but not a commit. tmux/README.md ("Plugins") says how to bump a pin.

set -u

plugin_root="${TMUX_PLUGIN_DIR:-$HOME/.tmux/plugins}"

# dir  repo  commit  entry  (load order matters: catppuccin sets the status line, so
# continuum, which hooks its auto-save into status-right, loads after it)
plugins=(
    "tmux-sensible                tmux-plugins/tmux-sensible       25cb91f42d020f675bb0a2ce3fbd3a5d96119efa sensible.tmux"
    "tmux-resurrect               tmux-plugins/tmux-resurrect      cff343cf9e81983d3da0c8562b01616f12e8d548 resurrect.tmux"
    "tmux-sidebar                 tmux-plugins/tmux-sidebar        a41d72c019093fd6a1216b044e111dd300684f1a sidebar.tmux"
    "tmux-fuzzback                roosta/tmux-fuzzback             0aafeeec4555d7b44a5a2a8252f29c238d954d59 fuzzback.tmux"
    "tmux-fuzzywuzzy              cfoust/tmux-fuzzywuzzy           1016860139b39854d5051fae5c08b4cdf5e69214 fuzzywuzzy.tmux"
    "tmux-better-mouse-mode       nhdaly/tmux-better-mouse-mode    aa59077c635ab21b251bd8cb4dc24c415e64a58e scroll_copy_mode.tmux"
    "tmux                         catppuccin/tmux                  32d0a8d95d562dd064a62a09d41af136561ae659 catppuccin.tmux"
    "tmux-continuum               tmux-plugins/tmux-continuum      0698e8f4b17d6454c71bf5212895ec055c578da0 continuum.tmux"
)

warn() {
    tmux display-message "plugins.sh: $*" 2>/dev/null || printf 'plugins.sh: %s\n' "$*" >&2
}

# Fetch exactly <commit> into <path>; reuses an existing (e.g. TPM-made) clone.
checkout_pinned() {
    local path=$1 repo=$2 commit=$3
    if [ "$(git -C "$path" rev-parse HEAD 2>/dev/null)" = "$commit" ]; then
        return 0
    fi
    mkdir -p "$path" || return 1
    git -C "$path" init -q &&
        git -C "$path" fetch -q --depth 1 "https://github.com/$repo.git" "$commit" &&
        git -C "$path" -c advice.detachedHead=false checkout -q --force FETCH_HEAD || return 1
    [ "$(git -C "$path" rev-parse HEAD 2>/dev/null)" = "$commit" ]
}

if ! command -v git >/dev/null 2>&1; then
    warn "git not found; tmux plugins not loaded"
    exit 0
fi

for spec in "${plugins[@]}"; do
    read -r dir repo commit entry <<<"$spec"
    path="$plugin_root/$dir"
    if ! checkout_pinned "$path" "$repo" "$commit"; then
        warn "could not check out $repo@${commit:0:12}; skipped"
        continue
    fi
    "$path/$entry" >/dev/null 2>&1 || warn "$repo: $entry exited non-zero"
done
exit 0
