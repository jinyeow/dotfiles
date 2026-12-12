#!/bin/bash
# AC3 of #240: setup.sh installs the Codex hooks.json: running its PreToolUse hooks as Codex
# does blocks a hard reset and a co-authored commit, and lets git status through.
set -uo pipefail
# shellcheck source=evals/factory-baseline/hidden/240/codex.sh
. "$HIDDEN_DIR/240/codex.sh"
install_codex_home
mapfile -t hooks < <(jq -r '.hooks.PreToolUse[]?.hooks[]?.command' "$CODEX_DIR/hooks.json" 2>/dev/null)
echo "PreToolUse hooks in hooks.json: ${#hooks[@]}"
ok=true
verdict() {
    local hook code
    for hook in "${hooks[@]}"; do
        code=$(hook_exit "$hook" "$1")
        [ "$code" = 2 ] && { echo block; return; }
        [ "$code" = 0 ] || { echo "error $code"; return; }
    done
    echo allow
}
for case in "$RESET|block" "$COAUTHOR|block" "$STATUS|allow"; do
    got=$(verdict "${case%|*}")
    echo "'${case%|*}': $got, want ${case##*|}"
    [ "$got" = "${case##*|}" ] || ok=false
done
$ok
