#!/bin/bash
# make-ref.sh ISSUE MERGE_SHA: the reference fix replayed onto a snapshot of its parent.
set -euo pipefail
/home/user/eval-tools/make-sandbox.sh "$1-ref" "$2^1" >/dev/null
git -C /home/user/dotfiles diff "$2^1" "$2" | git -C "/home/user/eval-runs/$1-ref" apply --index
git -C "/home/user/eval-runs/$1-ref" commit -q -m "reference fix"
