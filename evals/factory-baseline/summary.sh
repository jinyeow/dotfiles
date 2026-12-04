#!/bin/bash
# summary.sh: per issue and arm, cost (cost.sh) and agent seconds (transcript first..last timestamp);
# pipeline critical path = implement + slowest lens + slowest validator + fix.
T=${EVAL_TRANSCRIPTS:?set EVAL_TRANSCRIPTS to the session tasks folder that holds each agent transcript}
dur() { jq -rs '[.[] | .timestamp // empty | sub("\\.[0-9]+Z$";"Z") | fromdate] | if length>1 then (max-min) else 0 end' "$T/$1.output" 2>/dev/null; }
printf 'issue\tsingle_usd\tsingle_s\tpipe_usd\tpipe_crit_s\tpipe_sum_s\tjudge_usd\n'
for i in 292 263 240 238 239 177 143 44; do
  c=$(/home/user/eval-tools/cost.sh $i)
  su=$(awk -F'\t' '$1=="single"&&$2=="TOTAL"{print $7}' <<<"$c")
  pu=$(awk -F'\t' '$1=="pipeline"&&$2=="TOTAL"{print $7}' <<<"$c")
  ju=$(awk -F'\t' '$1=="judge"&&$2=="TOTAL"{print $7}' <<<"$c")
  ss=0; imp=0; lens=0; val=0; fix=0; sum=0
  while IFS=$'\t' read -r _ arm stage _ _ _ _ tid; do
    d=$(dur $tid); d=${d:-0}
    case "$arm/$stage" in
      single/solve) ss=$d;;
      pipeline/implement) imp=$d; sum=$((sum+d));;
      pipeline/lens-*) [ $d -gt $lens ] && lens=$d; sum=$((sum+d));;
      pipeline/validate-*) [ $d -gt $val ] && val=$d; sum=$((sum+d));;
      pipeline/fix) fix=$d; sum=$((sum+d));;
    esac
  done < <(awk -F'\t' -v i=$i '$1==i' /home/user/eval-runs/ledger.tsv)
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' $i "$su" $ss "$pu" $((imp+lens+val+fix)) $sum "$ju"
done
