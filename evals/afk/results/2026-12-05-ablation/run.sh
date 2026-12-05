#!/bin/bash
# abl-run.sh ARM N: one review-only ablation run on a fresh copy of the seeded fixture.
set -uo pipefail
arm=$1 n=$2 S=<scratch>
dir=/home/user/eval-runs/abl-$arm-$n out=/home/user/eval-runs/abl-$arm-$n.jsonl
rm -rf "$dir"; cp -a /home/user/eval-runs/abl-fixture "$dir"
export TMPDIR="$dir.tmp"; rm -rf "$TMPDIR"; mkdir -p "$TMPDIR"
cp "$S/second-opinion.md" "$TMPDIR/"
base="Eval run, unattended: ask nothing and never wait for an answer. In this repository, run the code-review skill on branch \`fixture\` (checked out) against \`main\`. The spec is \`.agents/runs/177/spec.md\`, risk tier T2. Follow code-review as written: one fresh subagent per lens in every cycle, each named in its description (\`Bugs lens\`), then the validation pass. Write the final report to \`.agents/runs/177/REVIEW.md\`. Do not edit any other file. Put every temporary file, the facts file and lens briefs included, under \$TMPDIR ($TMPDIR)."
model=opus; extra=(--settings "$S/hook-settings.json")
case $arm in
  base) note=" Second opinion: no.";;
  A) model=sonnet; note=" Second opinion: no.";;
  B) note=" Second opinion: no. Eval arm: do not run the Standards, Docs or Architecture lens, even where their triggers match; list them under Not covered.";;
  C) extra=(); base=${base/one fresh subagent per lens in every cycle, each named in its description (\`Bugs lens\`)/lenses two to a subagent (for example Bugs and Security in one), each subagent named in its description (\`Bugs and Security lenses\`)}; note=" Second opinion: no.";;
  D) note=" Second opinion: no. Eval arm: skip the validation pass; rate and label each finding from the lens's own report, and say in the report that validation was skipped.";;
  V) note=" Second opinion: yes, already run. Its report is at \`$TMPDIR/second-opinion.md\`. Do not run another second opinion; take that report as the second opinion's findings, which go through the same validation as the lenses' findings.";;
  W) note=" Second opinion: yes, already run. Its report is at \`$TMPDIR/second-opinion.md\`. Do not run another second opinion; take that report as the second opinion's findings. Eval arm: skip the validation pass; rate and label each finding from the lens's or the second opinion's own report, and say in the report that validation was skipped.";;
  E) note=" Second opinion: yes, from Codex. Codex 0.174.0 has no MCP server mode, so call it read-only through Bash instead of the \`codex\` MCP tool, in the background and in parallel with the lenses: \`codex exec --sandbox read-only --skip-git-repo-check -c approval_policy=never -c model_reasoning_effort=medium -o <file> '<prompt>'\`, where the prompt holds the lens briefs, the rubric and the diff command. Its findings go through the same validation as the lenses' findings.";;
esac
cd "$dir" && CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=3 CLAUDE_CODE_EFFORT_LEVEL=medium timeout 3500 \
  claude --model $model "${extra[@]}" -p "$base$note" --permission-mode bypassPermissions \
  --output-format stream-json --verbose > "$out" 2>"$out.err"
echo "abl-$arm-$n exit=$? cost=$(jq -r 'select(.type=="result") | .total_cost_usd' "$out" | tail -1)"
