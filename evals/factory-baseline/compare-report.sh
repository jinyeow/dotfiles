#!/bin/bash
# compare-report.sh DIR: writes DIR/report.md from DIR/plan.tsv, the planned runs, and DIR/runs.tsv,
# one row per comparison run (the columns are in the README's "Comparing skills before and after"
# section). A planned run with no row counts as missing, and a setup-error run, stopped by the
# machine, counts like a missing one but has its own list. Per task and arm it
# gives the run count and the mean, min and max of each metric, then the extra USD per escaped
# defect avoided and the verdict of the decision rule fixed before the runs.
set -euo pipefail
dir=${1:?usage: compare-report.sh DIR}
[ -f "$dir/runs.tsv" ] || { echo "no runs.tsv in $dir" >&2; exit 2; }
[ -f "$dir/plan.tsv" ] || { echo "no plan.tsv in $dir" >&2; exit 2; }

program=$(cat <<'AWK'
function fmt(x) { return sprintf("%.2f", x) }
function add(t, a, m, v,    k) {
    k = t SUBSEP a SUBSEP m
    if (!(k in n)) { n[k] = 0; sum[k] = 0; lo[k] = v; hi[k] = v }
    n[k]++; sum[k] += v
    if (v < lo[k]) lo[k] = v
    if (v > hi[k]) hi[k] = v
}
function cell(t, a, m,    k) {
    k = t SUBSEP a SUBSEP m
    if (!(k in n)) return "0 | - | - | -"
    return n[k] " | " fmt(sum[k] / n[k]) " | " fmt(lo[k]) " | " fmt(hi[k])
}
FILENAME == ARGV[1] {
    if (FNR > 1) { planned[++nplanned] = $1 SUBSEP $2 SUBSEP $3; if (!($1 in seen)) { seen[$1] = 1; tasks[++ntasks] = $1 } }
    next
}
FNR == 1 { for (i = 1; i <= NF; i++) col[$i] = i; next }
{
    t = $col["task"]; a = $col["arm"]; outcome = $col["outcome"]
    if (!(t in seen)) { seen[t] = 1; tasks[++ntasks] = t }
    hasrow[t, a, $col["rep"]] = 1
    total++
    runs[total] = sprintf("| #%s | %s | %s | %s | %s | %s | %s |", t, a, $col["rep"], outcome, $col["note"], $col["ledger"], $col["transcript"])
    entry = sprintf("- #%s %s rep %s: %s", t, a, $col["rep"], $col["note"])
    if (outcome == "missing") { missing[++nmissing] = entry; next }
    if (outcome == "setup-error") { machine[++nmachine] = entry; next }
    covered++
    if (outcome == "rail") { rails[++nrails] = entry; railcount[t, a]++ }
    for (i = 1; i <= ncost; i++) add(t, a, cost[i], $col[cost[i]])
    usdtotal[a] += $col["usd"]
    if (outcome != "shipped") next
    for (i = 1; i <= nquality; i++) add(t, a, quality[i], $col[quality[i]])
    escapedtotal[a] += $col["escaped"]; falsepass[a] += $col["false_pass"]
}
BEGIN {
    FS = "\t"
    nquality = split("escaped judge_ac_pass caught ev_real ev_test ev_missing false_pass", quality, " ")
    ncost = split("usd usd_verify seconds", cost, " ")
    label["escaped"] = "Escaped HIGH or MED defects"; label["judge_ac_pass"] = "Judge AC passes"
    label["caught"] = "Defects caught before the PR"; label["ev_real"] = "Evidence rows: real run"
    label["ev_test"] = "Evidence rows: test only"; label["ev_missing"] = "Evidence rows: missing"
    label["false_pass"] = "False-pass evidence rows"; label["usd"] = "API-equivalent USD"
    label["usd_verify"] = "Verification USD"; label["seconds"] = "Critical-path seconds"
}
END {
    for (i = 1; i <= nplanned; i++) {
        if (planned[i] in hasrow) continue
        split(planned[i], key, SUBSEP)
        total++
        runs[total] = sprintf("| #%s | %s | %s | not run |  |  |  |", key[1], key[2], key[3])
        missing[++nmissing] = sprintf("- #%s %s rep %s: not run, runs.tsv has no row for it", key[1], key[2], key[3])
    }
    print "# Comparison of the skills before and after"
    print ""
    print "Runs covered: " covered " of " total
    print ""
    print "Quality metrics count shipped runs only. Cost and time count shipped runs and runs stopped by a rail."
    for (ti = 1; ti <= ntasks; ti++) {
        t = tasks[ti]
        print ""
        print "## Task #" t
        print ""
        print "| Metric | old runs | old mean | old min | old max | new runs | new mean | new min | new max |"
        print "|---|---|---|---|---|---|---|---|---|"
        for (i = 1; i <= nquality; i++) print "| " label[quality[i]] " | " cell(t, "old", quality[i]) " | " cell(t, "new", quality[i]) " |"
        for (i = 1; i <= ncost; i++) print "| " label[cost[i]] " | " cell(t, "old", cost[i]) " | " cell(t, "new", cost[i]) " |"
        line = "| Verification share of USD"
        for (ai = 1; ai <= 2; ai++) {
            a = ai == 1 ? "old" : "new"
            k = t SUBSEP a SUBSEP "usd"; kv = t SUBSEP a SUBSEP "usd_verify"
            line = line " | " ((k in n) && sum[k] > 0 ? sprintf("%.0f%%", 100 * sum[kv] / sum[k]) : "-")
        }
        print line " |"
        print "| Runs stopped by a rail | " (railcount[t, "old"] + 0) " | " (railcount[t, "new"] + 0) " |"
    }

    print ""
    print "## Totals"
    print ""
    print "| Arm | Escaped HIGH or MED defects | False-pass evidence rows | API-equivalent USD |"
    print "|---|---|---|---|"
    for (ai = 1; ai <= 2; ai++) {
        a = ai == 1 ? "old" : "new"
        print "| " a " | " (escapedtotal[a] + 0) " | " (falsepass[a] + 0) " | " fmt(usdtotal[a]) " |"
    }
    avoided = escapedtotal["old"] - escapedtotal["new"]
    print ""
    if (avoided > 0) print "Extra USD per escaped defect avoided: " fmt((usdtotal["new"] - usdtotal["old"]) / avoided)
    else print "Extra USD per escaped defect avoided: n/a, the new arm avoided no escaped defect"

    rule1 = escapedtotal["new"] < escapedtotal["old"]
    worse = ""; overlap = 1
    for (ti = 1; ti <= ntasks; ti++) {
        t = tasks[ti]
        ko = t SUBSEP "old" SUBSEP "escaped"; kn = t SUBSEP "new" SUBSEP "escaped"
        if (!(ko in n) || !(kn in n)) continue
        if (sum[kn] / n[kn] > sum[ko] / n[ko]) worse = worse " #" t
        if (lo[ko] > hi[kn] || lo[kn] > hi[ko]) overlap = 0
    }
    rule2 = worse == ""
    rule3 = falsepass["new"] == 0
    print ""
    print "## Decision rule"
    print ""
    print "(1) The new arm's total escaped HIGH and MED defects is lower than the old arm's: " (rule1 ? "holds" : "fails") " (old " (escapedtotal["old"] + 0) ", new " (escapedtotal["new"] + 0) ")."
    print "(2) No task has a higher mean escaped-defect count in the new arm: " (rule2 ? "holds." : "fails on" worse ".")
    print "(3) The new arm has no false-pass evidence row: " (rule3 ? "holds." : "fails: " falsepass["new"] " false-pass evidence rows.")
    print "Inconclusive when the arms' min-to-max ranges of escaped defects overlap on every task: " (overlap ? "they do." : "they do not.")
    print ""
    if (overlap) verdict = "inconclusive"
    else if (rule1 && rule2 && rule3) verdict = "worth it"
    else verdict = "not worth it"
    print "Verdict: " verdict

    print ""
    print "## Runs stopped by a rail or missing"
    print ""
    print "Stopped by a rail:"
    if (!nrails) print "- none"
    for (i = 1; i <= nrails; i++) print rails[i]
    print ""
    print "Stopped by the machine:"
    if (!nmachine) print "- none"
    for (i = 1; i <= nmachine; i++) print machine[i]
    print ""
    print "Missing:"
    if (!nmissing) print "- none"
    for (i = 1; i <= nmissing; i++) print missing[i]

    print ""
    print "## Runs"
    print ""
    print "| Task | Arm | Rep | Outcome | Note | Ledger | Transcript |"
    print "|---|---|---|---|---|---|---|"
    for (i = 1; i <= total; i++) print runs[i]
}
AWK
)

tmp=$(mktemp)
awk "$program" "$dir/plan.tsv" "$dir/runs.tsv" > "$tmp"
mv "$tmp" "$dir/report.md"
echo "wrote $dir/report.md"
