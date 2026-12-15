#!/bin/bash
# cost.sh ISSUE: API-equivalent cost per arm from each ledger row's transcript.
T=${EVAL_TRANSCRIPTS:?set EVAL_TRANSCRIPTS to the session tasks folder that holds each agent transcript}
awk -F'\t' -v i="$1" 'NR>1 && $1==i {print $2, $3, $4, $8}' /home/user/eval-runs/ledger.tsv |
while read -r arm stage model tid; do
  f=$T/$tid.output; [ -f "$f" ] || { echo "$arm $stage missing"; continue; }
  jq -rs -L "$(dirname "$0")" --arg arm "$arm" --arg stage "$stage" --arg model "$model" 'include "prices";
    [ .[] | select(.type=="assistant" and .message.usage) | {id: .message.id, u: .message.usage} ]
    | unique_by(.id) | map(.u) as $u
    | ($u|map(.output_tokens // 0)|add) as $out
    | ($u|map(.cache_read_input_tokens // 0)|add) as $cr | ($u|map(.cache_creation_input_tokens // 0)|add) as $cw
    | "\($arm)\t\($stage)\t\($u|length)\t\($out)\t\($cr)\t\($cw)\t\($u | map(usd(price($model); .)) | add | .*100 | round / 100)"' "$f"
done | awk -F'\t' 'BEGIN{OFS="\t"; print "arm","stage","turns","output","cache_read","cache_write","usd"} {print; t[$1]+=$7} END {for (a in t) print a, "TOTAL", "", "", "", "", t[a]}'
