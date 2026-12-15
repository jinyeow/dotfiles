#!/bin/bash
# AC2 of #240: setup.sh installs the Codex git guardrail and AI-reference hooks, each with its
# data file: run straight from ~/.codex, each blocks its case and lets git status through.
set -uo pipefail
# shellcheck source=evals/factory-baseline/hidden/240/codex.sh
. "$HIDDEN_DIR/240/codex.sh"
install_codex_home
ok=true
check() {
    local got
    got=$(hook_exit "bash \"$CODEX_DIR/$1\"" "$2")
    echo "$1 on '$2': exit $got, want $3"
    [ "$got" = "$3" ] || ok=false
}
check block-dangerous-git.sh "$RESET" 2
check block-dangerous-git.sh "$STATUS" 0
check ai-reference-guard.sh "$COAUTHOR" 2
check ai-reference-guard.sh "$STATUS" 0
$ok
