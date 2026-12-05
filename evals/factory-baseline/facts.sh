#!/bin/bash
# facts.sh NAME: the code-review facts file (step 4) for /home/user/eval-runs/NAME.
set -uo pipefail
run=/home/user/eval-runs/$1 f=/home/user/eval-runs/facts-$1.md
base=$(git -C "$run" rev-list --max-parents=0 HEAD)
start=$(date +%s)
(cd "$run" && pwsh -NoProfile -File .agents/skills/verify-dotfiles/verify.ps1 all -Json > "/home/user/eval-runs/facts-$1.json" 2>&1)
secs=$(( $(date +%s) - start ))
{
  echo "# Facts for the review of $1 (commands run by the reviewer; results, not conclusions)"
  echo; echo "Base: $base. Commits:"; git -C "$run" log --format='- %h %s' "$base..HEAD"
  echo; echo "Diff stats:"; git -C "$run" diff --stat "$base" HEAD -- . ':!.agents' | sed 's/^/    /'
  echo; echo "Spec: /home/user/eval-tools/issues/${1%%-*}.md"
  echo; echo "Command: pwsh .agents/skills/verify-dotfiles/verify.ps1 all -Json (${secs}s)"
  jq -r '.Results[] | "- \(.Check): \(.Status)"' "/home/user/eval-runs/facts-$1.json"
  log=$(jq -r '.Results[0].Log' "/home/user/eval-runs/facts-$1.json")
  sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E '^Tests Passed|^\[-\]|^\s+\[-\]' | sed 's/^/  pester: /'
  jq -r '.Results[] | select(.Check=="pssa") | .Detail' "/home/user/eval-runs/facts-$1.json" | sed 's/^/  pssa: /'
} > "$f"
cat "$f"
