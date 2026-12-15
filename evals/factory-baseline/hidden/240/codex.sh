# shellcheck shell=bash disable=SC2034  # CODEX_DIR and the case commands are read by the checks that source this file.
# install_codex_home: runs `setup.sh -m codex` from this tree with a temporary HOME and fake
# codex and claude commands, then sets CODEX_DIR to the installed ~/.codex and SCAN_REPO to a git
# repo with the AI-reference scan on.
install_codex_home() {
    local work
    work=$(mktemp -d)
    mkdir -p "$work/home" "$work/bin"
    for tool in codex claude; do
        printf '#!/bin/sh\nexit 0\n' > "$work/bin/$tool"
        chmod +x "$work/bin/$tool"
    done
    HOME="$work/home" PATH="$work/bin:$PATH" timeout 300 bash setup.sh -m codex > "$work/setup.log" 2>&1
    echo "setup.sh -m codex: exit $?"
    CODEX_DIR="$work/home/.codex"
    SCAN_REPO="$work/repo"
    git init -q "$SCAN_REPO"
    git -C "$SCAN_REPO" config work.aiReferenceScan true
}

# hook_exit HOOK_COMMAND COMMAND: runs HOOK_COMMAND as Codex does, with a Bash tool payload for
# COMMAND on stdin, from SCAN_REPO, and prints its exit code (2 blocks the command).
hook_exit() {
    jq -cn --arg c "$2" --arg d "$SCAN_REPO" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' |
        (cd "$SCAN_REPO" && HOME="${CODEX_DIR%/.codex}" bash -c "$1" >/dev/null 2>&1)
    echo $?
}

RESET='git reset --hard'
COAUTHOR='git commit -m "fix" -m "Co-Authored-By: Claude <noreply@anthropic.com>"'
STATUS='git status'
