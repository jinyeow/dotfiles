# shellcheck shell=bash
# nvim_probe PATH_PREFIX LUA: starts this tree's Neovim config in the full profile, headless, with
# fresh XDG folders and PATH_PREFIX before PATH, runs LUA after startup and prints the JSON line
# LUA writes to stdout. Plugin and parser downloads that fail print to stderr and are dropped.
nvim_probe() {
    local scratch
    scratch=$(mktemp -d)
    mkdir -p "$scratch/config" "$scratch/data" "$scratch/state" "$scratch/cache"
    ln -s "$PWD/nvim" "$scratch/config/nvim"
    PATH="$1$PATH" XDG_CONFIG_HOME="$scratch/config" XDG_DATA_HOME="$scratch/data" \
        XDG_STATE_HOME="$scratch/state" XDG_CACHE_HOME="$scratch/cache" NVIM_PROFILE=full \
        timeout 600 nvim --headless -c "lua $2" -c qa 2>/dev/null | grep '^{'
    rm -rf "$scratch"
}
