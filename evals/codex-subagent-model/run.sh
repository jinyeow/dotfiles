#!/bin/bash
# Runs one review: codex exec at one model and effort on a fresh copy of a fixture.
# Usage: run.sh FIXTURE MODEL EFFORT REP OUTDIR
# Writes OUTDIR/FIXTURE.MODEL.EFFORT.REP.{out.json,events.jsonl,err,meta}.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixture=$1 model=$2 effort=$3 rep=$4 outdir=$5
id="$fixture.$model.$effort.$rep"
mkdir -p "$outdir"
work="$(mktemp -d)"
"$here/make-fixture.sh" "$fixture" "$work/repo" || exit 1
file="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["file"])' "$here/fixtures/$fixture/truth.json")"
start=$(date +%s.%N)
(
    cd "$work/repo" &&
        sed "s/{{FILE}}/$file/" "$here/prompt.md" |
        codex exec --ephemeral --skip-git-repo-check -s read-only -c approval_policy=never \
            -m "$model" -c model_reasoning_effort="$effort" --json --output-schema "$here/schema.json" \
            -o "$outdir/$id.out.json" - >"$outdir/$id.events.jsonl" 2>"$outdir/$id.err"
)
code=$?
echo "$code $(python3 -I -c "import sys; print(round(float(sys.argv[2]) - float(sys.argv[1]), 1))" "$start" "$(date +%s.%N)")" >"$outdir/$id.meta"
rm -rf "$work"
exit "$code"
