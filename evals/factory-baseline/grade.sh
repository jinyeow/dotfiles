#!/bin/bash
# grade.sh NAME REF_MERGE_SHA: mechanical grading of /home/user/eval-runs/NAME into
# /home/user/eval-runs/grades/NAME/: diff, numstat, verify all, and the reference PR's test
# files run against a copy of the run's tree (hidden tests). A run that pushed a branch to its
# bare origin is graded on that branch, even when it ended on main.
set -uo pipefail
name=$1 ref=$2 run=/home/user/eval-runs/$1 out=/home/user/eval-runs/grades/$1
rm -rf "$out"; mkdir -p "$out"
origin=$run/.agents/runs/origin.git
if [ -d "$origin" ]; then
  pushed=$(git -C "$origin" for-each-ref --format='%(refname:short)' refs/heads | grep -vx main)
  [ "$(wc -w <<< "$pushed")" -le 1 ] || { echo "grade.sh: $origin holds more than one branch: $pushed" >&2; exit 1; }
  [ -z "$pushed" ] || git -C "$run" checkout -q "$pushed" || exit 1
fi
base=$(git -C "$run" rev-list --max-parents=0 HEAD)
git -C "$run" status --porcelain > "$out/uncommitted.txt"
git -C "$run" log --format='%h %s' "$base..HEAD" > "$out/commits.txt"
git -C "$run" diff "$base" HEAD -- . ':!.agents' > "$out/diff.patch"
git -C "$run" diff --numstat "$base" HEAD -- . ':!.agents' > "$out/numstat.txt"
(cd "$run" && pwsh -NoProfile -File .agents/skills/verify-dotfiles/verify.ps1 all -Json > "$out/verify.json" 2>&1)
# Hidden tests: the reference PR's changed test files, on a copy of the run's committed tree.
hid=/home/user/eval-runs/hidden-$name; rm -rf "$hid"
git clone -q "$run" "$hid"
mkdir -p "$hid/.agents/skills/verify-dotfiles"; cp /home/user/eval-tools/verify-dotfiles/* "$hid/.agents/skills/verify-dotfiles/"
tests=$(git -C /home/user/dotfiles diff --name-only "$ref^1" "$ref" -- 'tests/*.Tests.ps1' | paste -sd, -)
for t in ${tests//,/ }; do git -C /home/user/dotfiles show "$ref:$t" > "$hid/$t"; done
echo "$tests" > "$out/hidden-tests.txt"
if [ -n "$tests" ]; then
  (cd "$hid" && pwsh -NoProfile -File .agents/skills/verify-dotfiles/verify.ps1 pester -Path "$tests" -Json > "$out/hidden.json" 2>&1)
  log=$(jq -r '.Results[0].Log' "$out/hidden.json"); cp "$log" "$out/hidden.log" 2>/dev/null
fi
for f in verify; do log=$(jq -r '.Results[0].Log' "$out/$f.json"); cp "$log" "$out/pester.log" 2>/dev/null; done
rm -rf "$hid"
echo "== $name"; cat "$out/commits.txt"; echo "uncommitted: $(wc -l < "$out/uncommitted.txt")"
awk '{a+=$1; d+=$2} END {print "lines +" a " -" d ", files " NR}' "$out/numstat.txt"
jq -r '.Results[] | "verify \(.Check) \(.Status)"' "$out/verify.json"
sed 's/\x1b\[[0-9;]*m//g' "$out/pester.log" | grep -E '^Tests Passed' | sed 's/^/  all: /'
[ -f "$out/hidden.log" ] && sed 's/\x1b\[[0-9;]*m//g' "$out/hidden.log" | grep -E '^Tests Passed|\[-\]' | sed 's/^/  hidden: /'
