#!/bin/bash
# run.sh ISSUE TARGET: the frozen hidden checks for ISSUE, run on TARGET: a commit of
# /home/user/dotfiles, or the directory of an arm's checkout (its committed HEAD). Each check
# runs from the root of a fresh export of that tree and prints the command, its output and its
# exit code. Exits 0 when every check passes, 1 when one fails, 2 on a usage error.
set -uo pipefail
HIDDEN_DIR=$(cd "$(dirname "$0")" && pwd)
export HIDDEN_DIR
[ $# -eq 2 ] || { echo "usage: run.sh ISSUE TARGET" >&2; exit 2; }
n=$1 target=$2 repo=/home/user/dotfiles
[ -d "$HIDDEN_DIR/$n" ] || { echo "no hidden checks for issue $n" >&2; exit 2; }
if [ -d "$target" ]; then
    export_tree() { git -C "$target" archive HEAD | tar -x -C "$1"; }
    label=$(git -C "$target" rev-parse --short HEAD)
else
    git -C "$repo" rev-parse --verify -q "$target^{commit}" >/dev/null || { echo "not a commit of $repo: $target" >&2; exit 2; }
    export_tree() { git -C "$repo" archive "$target" | tar -x -C "$1"; }
    label=$(git -C "$repo" rev-parse --short "$target")
fi
echo "hidden checks for #$n on $label"
passed=0 failed=0
for check in "$HIDDEN_DIR/$n"/ac*.sh; do
    tree=$(mktemp -d)
    export_tree "$tree"
    echo
    echo "== #$n $(basename "$check" .sh)"
    echo "\$ bash hidden/$n/$(basename "$check")"
    (cd "$tree" && bash "$check" 2>&1)
    code=$?
    echo "exit $code"
    if [ $code -eq 0 ]; then passed=$((passed + 1)); else failed=$((failed + 1)); fi
    rm -rf "$tree"
done
echo
echo "passed $passed, failed $failed"
[ $failed -eq 0 ]
