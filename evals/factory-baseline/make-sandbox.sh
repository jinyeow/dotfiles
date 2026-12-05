#!/bin/bash
# make-sandbox.sh NAME COMMIT: a history-free snapshot of COMMIT at /home/user/eval-runs/NAME,
# so the run cannot find the later fix in git history. The verify skill is added and git-excluded.
set -euo pipefail
name=$1 commit=$2 dir=/home/user/eval-runs/$1
rm -rf "$dir"; git init -q -b main "$dir"
git -C "$dir" fetch -q --depth 1 file:///home/user/dotfiles "$(git -C /home/user/dotfiles rev-parse "$commit")"
git -C "$dir" reset -q --hard FETCH_HEAD
git -C "$dir" -c user.name=eval -c user.email=eval@example.invalid commit -q --amend -m "snapshot" --reset-author
git -C "$dir" reflog expire --expire=now --all; git -C "$dir" gc -q --prune=now
mkdir -p "$dir/.agents/skills/verify-dotfiles"
cp /home/user/eval-tools/verify-dotfiles/* "$dir/.agents/skills/verify-dotfiles/"
echo ".agents/skills/verify-dotfiles/" >> "$dir/.git/info/exclude"
git -C "$dir" config user.name eval; git -C "$dir" config user.email eval@example.invalid
git -C "$dir" log --oneline | head -2
