#!/bin/bash
# judge-prep.sh ISSUE [ARM_A ARM_B]: blind judge inputs in /home/user/eval-runs/judge-ISSUE. The arms
# (default single and pipeline) are assigned to X and Y by coin flip; the key goes to key-ISSUE.txt,
# which the judge is not shown.
set -euo pipefail
i=$1 a1=${2:-single} a2=${3:-pipeline} j=/home/user/eval-runs/judge-$1 g=/home/user/eval-runs/grades
rm -rf "$j"; mkdir -p "$j"
cp /home/user/eval-tools/issues/$i.md "$j/issue.md"; cp /home/user/eval-tools/ac/$i.md "$j/ac.md"
cp "$g/$i-ref/diff.patch" "$j/reference.patch"
if (( RANDOM % 2 )); then x=$a1 y=$a2; else x=$a2 y=$a1; fi
echo "X=$x Y=$y" > "/home/user/eval-runs/key-$i.txt"
for pair in "X:$x" "Y:$y"; do
  l=${pair%%:*} a=${pair#*:}
  cp "$g/$i-$a/diff.patch" "$j/$l.patch"
  { jq -r '.Results[] | "verify \(.Check): \(.Status)"' "$g/$i-$a/verify.json"
    sed 's/\x1b\[[0-9;]*m//g' "$g/$i-$a/pester.log" | grep -E '^Tests Passed|^\s*\[-\]' | sed 's/^/pester (all): /'
    echo "hidden tests: $(cat "$g/$i-$a/hidden-tests.txt")"
    [ -f "$g/$i-$a/hidden.log" ] && sed 's/\x1b\[[0-9;]*m//g' "$g/$i-$a/hidden.log" | grep -E '^Tests Passed|^\s*\[-\]' -A3 | sed 's/^/hidden: /'
  } > "$j/$l-checks.txt"
  # A neutral copy of the tree, so the path does not name the arm.
  rm -rf "$j/$l-tree"; git clone -q "/home/user/eval-runs/$i-$a" "$j/$l-tree"
done
ls "$j"
