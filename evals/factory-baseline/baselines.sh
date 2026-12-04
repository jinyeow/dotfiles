#!/bin/bash
# baselines.sh: verify all on each starting snapshot, then grade each reference fix.
while read -r i pr m; do
  out=/home/user/eval-runs/grades/$i-base; mkdir -p "$out"
  (cd /home/user/eval-runs/$i-base && pwsh -NoProfile -File .agents/skills/verify-dotfiles/verify.ps1 all -Json > "$out/verify.json" 2>&1)
  log=$(jq -r '.Results[0].Log' "$out/verify.json"); cp "$log" "$out/pester.log" 2>/dev/null
  /home/user/eval-tools/grade.sh $i-ref $m > /home/user/eval-runs/grades/$i-ref.summary 2>&1
done < /home/user/eval-tools/issues.tsv
echo "done"
