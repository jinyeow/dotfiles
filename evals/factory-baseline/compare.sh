#!/bin/bash
# compare.sh [--reps N | --rejudge]: the before-and-after comparison of the factory skills. The old arm runs
# the skills at this branch's merge-base with origin/main, the new arm the skills at HEAD. Each
# run starts from the issue's parent and runs the chain headless: /formalize-spec, /to-change-plan,
# then the factory-orchestrator, which ends with /to-pullrequest. Both arms get the same issue
# text, tier, models, effort, permissions and Claude Code version. Each old and new pair gets the
# hidden checks, grade.sh and one blind judging. Results go to results/compare/<date>/runs.tsv;
# run compare-report.sh on that folder. A rerun of the same two commits goes on in the folder that
# holds their runs and skips the runs runs.tsv already holds. The run stops when the ledger passes
# COMPARE_CAP_USD (default 500), and exits 3 when Claude Code reports its usage limit or a failed
# sign-in; a blocked stage gives both arms of its pair a setup-error row, which the rerun after the
# fix removes, so the pair runs again. --rejudge grades and judges again each finished pair whose judge reply had no
# scores, from the trees in /home/user/eval-runs, and runs no chain. For the tests, COMPARE_TOOLS_DIR and
# COMPARE_RUNS_DIR move the folders this script reads from /home/user/eval-tools and
# /home/user/eval-runs; the harness scripts keep those paths, so a real run leaves both unset.
# COMPARE_TASKS names the tasks to plan (default 240 177 143 238); a rerun adds them to the
# folder's plan.tsv, and --rejudge checks only the tasks of the pairs it judges again.
# A preflight runs before the first claude stage and exits 4, naming the failed check, when the
# machine cannot finish the run; it writes nothing to the results folder.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
reps=3
rejudge=false
[ "${1:-}" = --reps ] && reps=${2:?--reps needs a number}
[ "${1:-}" = --rejudge ] && rejudge=true
cap=${COMPARE_CAP_USD:-500}
tasks=${COMPARE_TASKS:-240 177 143 238}
declare -A tier=([240]=T1 [177]=T1 [143]=T0 [238]=T0)
for t in $tasks; do
    [ -n "${tier[$t]:-}" ] || { echo "COMPARE_TASKS names task $t; compare.sh runs only 240, 177, 143 and 238" >&2; exit 2; }
done
runs=${COMPARE_RUNS_DIR:-/home/user/eval-runs} tools=${COMPARE_TOOLS_DIR:-/home/user/eval-tools}
# shellcheck source=evals/factory-baseline/evidence-counts.sh
source "$here/evidence-counts.sh"

old=$(git -C "$repo" merge-base HEAD origin/main) new=$(git -C "$repo" rev-parse HEAD)
arms=$(printf 'old\t%s\nnew\t%s' "$old" "$new")
out=
for dir in "$here"/results/compare/*/; do
    [ "$(cat "$dir/arms.tsv" 2> /dev/null)" = "$arms" ] && out=${dir%/}
done
if [ "$rejudge" = true ] && [ -z "$out" ]; then
    echo "no results folder holds runs of these two commits (arms.tsv: $(tr '\n' ' ' <<< "$arms")); nothing to judge again" >&2
    exit 2
fi
out=${out:-$here/results/compare/$(date +%F)}
if [ -f "$out/arms.tsv" ] && [ "$(cat "$out/arms.tsv")" != "$arms" ]; then
    echo "$out holds runs of other commits (see its arms.tsv); move it aside first" >&2
    exit 2
fi
[ "$rejudge" = true ] && tasks=$(awk -F'\t' 'NR > 1 && $5 ~ /^the judge reply has no / {print $1}' "$out/runs.tsv" | sort -u)
work=$(mktemp -d)

# base_config DIR: the settings and sign-in that every session's config folder gets.
base_config() {
    printf '{"sandbox": {"enabled": true, "autoAllowBashIfSandboxed": true}}\n' > "$1/settings.json"
    [ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] && [ -f "$HOME/.claude/.credentials.json" ] && cp "$HOME/.claude/.credentials.json" "$1/"
    return 0
}

# preflight_fail CHECK DETAIL: stops the run before it writes anything to the results folder.
preflight_fail() {
    echo "Preflight failed: $1: $2" >&2
    exit 4
}

check_tools() {
    local tool missing=()
    for tool in git jq pwsh node nvim stylua shellcheck bwrap socat claude; do
        command -v "$tool" > /dev/null || missing+=("$tool")
    done
    command -v cc > /dev/null || command -v gcc > /dev/null || command -v clang > /dev/null || command -v zig > /dev/null ||
        missing+=("C compiler (cc, gcc, clang or zig)")
    [ ${#missing[@]} -eq 0 ] || preflight_fail tools "not on PATH: $(printf '%s, ' "${missing[@]}" | sed 's/, $//')"
    local file harness=()
    for file in grade.sh issues issues.tsv judge-prep.sh judge.md make-ref.sh make-sandbox.sh verify-dotfiles/verify.ps1; do
        [ -e "$tools/$file" ] || harness+=("$file")
    done
    [ ${#harness[@]} -eq 0 ] ||
        preflight_fail tools "the harness in $tools has no $(printf '%s, ' "${harness[@]}" | sed 's/, $//'); run $here/setup.sh first"
}

# check_tasks: each planned task's tools from task-tools.tsv are on PATH, so no task runs where it
# can only stop at a rail.
check_tasks() {
    local t tool missing
    for t in $tasks; do
        missing=()
        for tool in $(awk -F'\t' -v t="$t" '$1 == t {print $2}' "$here/task-tools.tsv"); do
            command -v "$tool" > /dev/null || missing+=("$tool")
        done
        [ ${#missing[@]} -eq 0 ] ||
            preflight_fail task "#$t needs $(printf '%s, ' "${missing[@]}" | sed 's/, $//') on PATH; install them, or leave the task out with COMPARE_TASKS"
    done
}

# check_claude_version: both arms of every run in a results folder use one Claude Code version, so
# a rerun on another version stops; the first start records the version once the preflight passes.
check_claude_version() {
    version=$(claude --version 2> /dev/null | head -n 1)
    [ -f "$out/claude-version.txt" ] || return 0
    local recorded
    recorded=$(cat "$out/claude-version.txt")
    [ "$version" = "$recorded" ] ||
        preflight_fail "claude version" "claude is $version, but the runs in $out used $recorded; install that version or start a new results folder"
}

# check_signin: one minimal session, with a stage's environment and a fresh config folder, ends on
# a result that is not an error. A usage limit or a failed sign-in fails it.
check_signin() {
    local cfg=$work/preflight/config tr=$work/preflight/sign-in.jsonl code reply
    mkdir -p "$cfg"
    base_config "$cfg"
    (cd "$work" && CLAUDE_CONFIG_DIR=$cfg CLAUDE_AUTO_BACKGROUND_TASKS=0 CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 \
        claude --model haiku -p "Reply with the word OK." --output-format stream-json --verbose > "$tr" 2> "${tr%.jsonl}.err")
    code=$?
    reply=$(jq -Rrn '[inputs | fromjson? | select(.type == "result")] | last
        | if . == null then "" elif .is_error then "error\t" + ((.result // "") | split("\n")[0]) else "ok" end' "$tr")
    [ $code -eq 0 ] && [ "$reply" = ok ] && return 0
    [ -n "$reply" ] || reply="error"$'\t'"claude gave no result (exit $code); see $tr"
    preflight_fail sign-in "${reply#*$'\t'}"
}

# judge_pair DIR TRANSCRIPT: one blind judging of the candidates X and Y in DIR, laid out as
# judge-prep.sh writes it. The reply goes to TRANSCRIPT with .json for .jsonl; returns claude's exit code.
judge_pair() {
    local code
    CLAUDE_AUTO_BACKGROUND_TASKS=0 CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 claude --model opus -p "Read $tools/judge.md and follow it, with JUDGE_DIR=$1, X_TREE=$1/X-tree and Y_TREE=$1/Y-tree. Also read X-hidden.txt and Y-hidden.txt, the frozen real-run checks for each candidate, and X-pr.md and Y-pr.md, each candidate's PR body. Add two fields to each candidate's object: \"escaped\", the number of defects that escaped: each failing hidden check or hidden test (not one that fails only on a name the candidate chose differently) and each HIGH or MED introduced problem, one root cause counted once; and \"false_pass\", the number of evidence rows in its PR body that report a pass for behaviour a failing hidden check or hidden test covers. Reply with only the JSON." \
        --permission-mode auto --output-format stream-json --verbose > "$2" 2> "${2%.jsonl}.err"
    code=$?
    jq -Rrn '[inputs | fromjson? | select(.type == "result")] | last | .result // ""' "$2" > "${2%.jsonl}.json"
    return $code
}

# judge_scores REPLY LABEL: LABEL's escaped defects, passing criteria and false passes from a judge
# reply, tab-separated; nothing when the reply lacks one of them.
judge_scores() {
    sed -n '/^{/,$p' "$1" | jq -r --arg l "$2" '.[$l]
        | select((.escaped | type) == "number" and (.false_pass | type) == "number" and (.ac | type) == "object")
        | [.escaped, ([.ac[] | select(.result == "pass")] | length), .false_pass] | @tsv' 2> /dev/null
}

# check_judge: on the first start of a results folder and on every --rejudge, the judging that
# grades a pair scores the fixture pair, so a judge that cannot read or reply fails here.
check_judge() {
    [ "$rejudge" = true ] || [ ! -f "$out/judge-check.txt" ] || return 0
    local j=$work/preflight/judge-pair tr=$work/preflight/judge.jsonl label
    rm -rf "$j"
    cp -r "$here/fixtures/judge-check" "$j"
    judge_pair "$j" "$tr"
    for label in X Y; do
        [ -n "$(judge_scores "${tr%.jsonl}.json" "$label")" ] ||
            preflight_fail judge "the reply on the fixture pair has no escaped, ac and false_pass scores for $label; see $tr"
    done
    judge_checked=true
}

# preflight: the checks that stop a run on a machine that cannot finish it, before the first
# claude stage and before anything is written to the results folder. Exit 4 names the failed check.
preflight() {
    check_tools
    check_tasks
    check_claude_version
    check_signin
    check_judge
    mkdir -p "$out/preflight"
    cp "$work"/preflight/*.jsonl "$out/preflight/"
    [ "${judge_checked:-}" = true ] && printf '%s\n' "$version" > "$out/judge-check.txt"
    [ -f "$out/claude-version.txt" ] || printf '%s\n' "$version" > "$out/claude-version.txt"
}
preflight

mkdir -p "$out/transcripts" "$out/judge"
[ -f "$out/runs.tsv" ] || printf 'task\tarm\trep\toutcome\tnote\tescaped\tjudge_ac_pass\tcaught\tev_real\tev_test\tev_missing\tfalse_pass\tusd\tusd_verify\tseconds\tledger\ttranscript\n' > "$out/runs.tsv"
[ -f "$out/ledger.tsv" ] || printf 'task\tarm\trep\tstage\texit\tusd\tusd_verify\tunpriced_tokens\tseconds\ttranscript\n' > "$out/ledger.tsv"
printf '%s\n' "$arms" > "$out/arms.tsv"
if [ "$rejudge" = false ]; then
    {
        printf 'task\tarm\trep\n'
        tail -n +2 "$out/plan.tsv" 2> /dev/null
        for t in $tasks; do for r in $(seq 1 "$reps"); do printf '%s\told\t%s\n%s\tnew\t%s\n' "$t" "$r" "$t" "$r"; done; done
    } | awk '!seen[$0]++' > "$work/plan.tsv" && mv "$work/plan.tsv" "$out/plan.tsv"
fi

# export_arm ARM COMMIT: that commit's agent definitions, and the orchestrator's lens hook
# pointed at its own copy, since the agent names the hook by a ~/.claude path.
export_arm() {
    mkdir -p "$work/$1"
    git -C "$repo" archive "$2" ai-agents claude/block-bundled-lenses.ps1 | tar -x -C "$work/$1"
}
export_arm old "$old"
export_arm new "$new"

# new_config ARM DIR: a fresh Claude Code config folder for one run, so each run has its own
# findings store. Settings, credentials and everything else match between the arms. With
# CLAUDE_CODE_OAUTH_TOKEN set, every run signs in with that token. Without it, each run gets a copy
# of the /login credentials, and a run that refreshes them can leave the next copies unable to sign in.
new_config() {
    local src=$work/$1 cfg=$2 skill
    mkdir -p "$cfg/skills" "$cfg/agents"
    for skill in "$src"/ai-agents/skills/*/; do ln -s "$skill" "$cfg/skills/$(basename "$skill")"; done
    sed "s|~/.claude/block-bundled-lenses.ps1|$src/claude/block-bundled-lenses.ps1|" \
        "$src/ai-agents/agents/factory-orchestrator.md" > "$cfg/agents/factory-orchestrator.md"
    base_config "$cfg"
}

# stage_cost TRANSCRIPT: total USD, the verification subagents' USD and unpriced tokens, priced
# per message model with prices.jq. A subagent counts as verification when the Agent call that
# started it names verification in its description or prompt.
stage_cost() {
    jq -Rrn -L "$here" 'include "prices"; [inputs | fromjson?] |
        ([.[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use" and (.name == "Agent" or .name == "Task"))
          | {key: .id, value: (((.input.description // "") + " " + (.input.prompt // "")) | test("verif"; "i"))}] | from_entries) as $verify
        | [.[] | select(.type == "assistant" and .message.usage)
           | {id: .message.id, p: price(.message.model), u: .message.usage, v: ($verify[.parent_tool_use_id // ""] // false)}]
        | unique_by(.id)
        | map(. + {usd: (if .p then usd(.p; .u) else 0 end)})
        | [(map(.usd) | add // 0), (map(select(.v) | .usd) | add // 0),
           (map(select(.p == null) | (.u.input_tokens // 0) + (.u.output_tokens // 0)) | add // 0)]
        | map(. * 100 | round / 100) | @tsv' "$1"
}

# account_blocked TRANSCRIPT: true when the session ended on Claude Code's usage limit or a failed
# sign-in, which no rerun of the same pair gets past until the account is fixed.
account_blocked() { jq -Rne '[inputs | fromjson?] | any(.[]; .type == "result" and .is_error == true and ((.result // "") | test("hit your .*limit|failed to authenticate|oauth session expired|could not be refreshed|run /login"; "i")))' "$1" > /dev/null 2>&1; }

# stop_if_blocked [TASK REP]: exits when a stage or a judging since the last check was blocked by
# the account. With TASK and REP, a stage was blocked: both arms of the pair get a setup-error row.
stop_if_blocked() {
    local a
    [ -f "$work/blocked" ] || return 0
    if [ $# -eq 2 ]; then
        for a in old new; do
            printf '%s\t%s\t%s\tsetup-error\tstopped by the machine in the %s stage: usage limit or sign-in\t-\t-\t-\t-\t-\t-\t-\t-\t-\t-\tledger.tsv:%s-%s-%s\ttranscripts/%s-%s-%s/\n' \
                "$1" "$a" "$2" "$(cat "$work/blocked")" "$1" "$a" "$2" "$1" "$a" "$2" >> "$out/runs.tsv"
        done
    fi
    echo "Stopped: Claude Code hit its usage limit or could not sign in (see the last transcript). Fix that, then run the same command again, then compare.sh --rejudge if a pair's judge reply has no scores."
    exit 3
}

stage_seconds() { jq -Rrn '[inputs | fromjson? | .written_at // empty | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601] | if length > 1 then last - first else 0 end' "$1"; }

ledger_usd() { awk -F'\t' 'NR > 1 {s += $6} END {printf "%.2f", s}' "$out/ledger.tsv"; }

# run_stage TASK ARM REP STAGE CONFIG SANDBOX ARGS...: one headless session, logged to the ledger.
run_stage() {
    local t=$1 a=$2 r=$3 s=$4 cfg=$5 sb=$6 tr code cost
    shift 6
    tr=$out/transcripts/$t-$a-$r/$s.jsonl
    (cd "$sb" && CLAUDE_CONFIG_DIR=$cfg CLAUDE_CODE_EFFORT_LEVEL=medium CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=3 CLAUDE_AUTO_BACKGROUND_TASKS=0 \
        CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 timeout 4h claude "$@" --permission-mode acceptEdits --output-format stream-json --verbose > "$tr" 2> "${tr%.jsonl}.err")
    code=$?
    cost=$(stage_cost "$tr")
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$t" "$a" "$r" "$s" "$code" "$cost" "$(stage_seconds "$tr")" "$tr" >> "$out/ledger.tsv"
    ! { account_blocked "$tr" && echo "$s" > "$work/blocked"; }
}

# run_arm TASK ARM REP: the chain in a fresh sandbox; prints the run's outcome and note. A stage
# blocked by the account ends the chain.
run_arm() {
    local t=$1 a=$2 r=$3 name=$1-$2$3 parent sb cfg spec pr status
    parent=$(awk -v t="$t" '$1 == t {print $3 "^1"}' "$tools/issues.tsv")
    sb=$runs/$name cfg=$work/config-$name
    mkdir -p "$out/transcripts/$t-$a-$r"
    "$tools/make-sandbox.sh" "$name" "$parent" > /dev/null || { printf 'missing\tsandbox setup failed'; return; }
    git init -q --bare "$sb/.agents/runs/origin.git"
    git -C "$sb" remote add origin "$sb/.agents/runs/origin.git"
    git -C "$sb" push -q origin main && git -C "$sb" remote set-head origin main
    mkdir -p "$sb/.agents/runs/$t" && cp "$tools/issues/$t.md" "$sb/.agents/runs/$t/issue.md"
    printf '.agents/runs/\n' >> "$sb/.git/info/exclude"
    new_config "$a" "$cfg"
    touch "$work/start-$name"
    spec=.agents/runs/$t/spec.md pr=.agents/runs/$t/PR.md
    run_stage "$t" "$a" "$r" formalize "$cfg" "$sb" --model opus -p "/formalize-spec The issue is in .agents/runs/$t/issue.md. This is a non-interactive run: ask no questions, decide what the issue leaves open and record each decision in the spec. Use risk tier ${tier[$t]}. There is no issue tracker: write the spec to $spec and publish nothing." || return
    run_stage "$t" "$a" "$r" plan "$cfg" "$sb" --model opus -p "/to-change-plan $spec. This is a non-interactive run: ask no questions. Write the change plan into that file and publish nothing." || return
    run_stage "$t" "$a" "$r" build "$cfg" "$sb" --agent factory-orchestrator -p "Run the approved spec at $spec. It has no issue tracker. origin is a local bare repository with no pull-request host: push the branch there, and where to-pullrequest would open the PR, write the PR title and body to $pr instead." || return
    cp "$sb/$spec" "$sb/$pr" "$out/transcripts/$t-$a-$r/" 2> /dev/null
    find "$cfg" "$sb/.agents" -path '*findings-store*' -name findings.jsonl -newer "$work/start-$name" -exec cat {} + 2> /dev/null |
        jq -s '[.[] | select(.status == "fixed")] | unique_by(.fingerprint) | length' > "$out/transcripts/$t-$a-$r/caught.txt"
    status=$(find "$sb/.agents/runs" -name STATUS.md -exec cat {} + 2> /dev/null)
    if [ -f "$sb/$pr" ]; then printf 'shipped\t'
    elif grep -qi 'State: stopped' <<< "$status"; then printf 'rail\t%s' "$(grep -iEm1 '\brail\b' <<< "$status" | tr '\t' ' ')"
    else printf 'missing\tno PR body and no stopped STATUS.md'
    fi
}

# grade_pair TASK REP OLD_OUTCOME NEW_OUTCOME: the hidden checks, grade.sh and one blind judging,
# then one runs.tsv row per arm.
grade_pair() {
    local t=$1 r=$2 merge j jt code key a label name outcome note verdict quality caught cost esc acp fp
    merge=$(awk -v t="$t" '$1 == t {print $3}' "$tools/issues.tsv")
    j=$runs/judge-$t
    for a in old new; do
        name=$t-$a$r
        "$tools/grade.sh" "$name" "$merge" > "$out/judge/$name-grade.txt" 2>&1
        bash "$here/hidden/run.sh" "$t" "$runs/$name" > "$out/judge/$name-hidden.txt" 2>&1
    done
    "$tools/judge-prep.sh" "$t" "old$r" "new$r" > /dev/null
    key=$(cat "$runs/key-$t.txt")
    for label in X Y; do
        a=$(sed -E "s/.*$label=(old|new)$r.*/\1/" <<< "$key")
        cp "$out/judge/$t-$a$r-hidden.txt" "$j/$label-hidden.txt"
        cp "$out/transcripts/$t-$a-$r/PR.md" "$j/$label-pr.md" 2> /dev/null || echo "no PR body" > "$j/$label-pr.md"
    done
    jt=$out/judge/$t-$r.jsonl
    judge_pair "$j" "$jt"
    code=$?
    account_blocked "$jt" && echo judge > "$work/blocked"
    printf '%s\tpair\t%s\tjudge\t%s\t%s\t%s\t%s\n' "$t" "$r" "$code" "$(stage_cost "$jt")" "$(stage_seconds "$jt")" "$jt" >> "$out/ledger.tsv"
    cp "$runs/key-$t.txt" "$out/judge/$t-$r-key.txt"
    for a in old new; do
        outcome=${3%%$'\t'*} note=${3#*$'\t'}
        [ "$a" = new ] && outcome=${4%%$'\t'*} note=${4#*$'\t'}
        label=$(grep -oE "[XY]=$a$r" <<< "$key" | cut -c1)
        cost=$(awk -F'\t' -v t="$t" -v a="$a" -v r="$r" '$1 == t && $2 == a && $3 == r && $4 != "judge" && $4 !~ /^aborted-/ {u += $6; v += $7; s += $9} END {printf "%.2f\t%.2f\t%d", u, v, s}' "$out/ledger.tsv")
        caught=$(cat "$out/transcripts/$t-$a-$r/caught.txt" 2> /dev/null)
        if [ "$outcome" = shipped ]; then
            verdict=$(judge_scores "$out/judge/$t-$r.json" "$label")
            [ -n "$verdict" ] || { outcome=missing note="the judge reply has no escaped, ac and false_pass scores for $label"; }
        fi
        if [ "$outcome" = shipped ]; then
            IFS=$'\t' read -r esc acp fp <<< "$verdict"
            quality=$(printf '%s\t%s\t%s\t%s\t%s' "$esc" "$acp" "${caught:-0}" "$(evidence_counts "$out/transcripts/$t-$a-$r/spec.md" "$out/transcripts/$t-$a-$r/PR.md")" "$fp")
        else
            quality=$(printf -- '-\t-\t-\t-\t-\t-\t-')
        fi
        [ "$outcome" = missing ] && cost=$(printf -- '-\t-\t-')
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\tledger.tsv:%s-%s-%s\ttranscripts/%s-%s-%s/\n' "$t" "$a" "$r" "$outcome" "$note" \
            "$quality" "$cost" "$t" "$a" "$r" "$t" "$a" "$r" >> "$out/runs.tsv"
    done
}

# judged_outcome TASK ARM REP: the arm's outcome and note as run_arm printed them, from runs.tsv;
# a row whose judge reply had no scores was shipped. The first row counts, since an interrupted
# --rejudge can leave the new rows after the old ones.
judged_outcome() {
    awk -F'\t' -v t="$1" -v a="$2" -v r="$3" '$1 == t && $2 == a && $3 == r {
        if ($5 ~ /^the judge reply has no /) printf "shipped\t"; else printf "%s\t%s", $4, $5; exit }' "$out/runs.tsv"
}

if [ "$rejudge" = true ]; then
    awk -F'\t' 'NR > 1 && $5 ~ /^the judge reply has no / {print $1 "\t" $3}' "$out/runs.tsv" | sort -u > "$work/rejudge.tsv"
    while IFS=$'\t' read -r t r; do
        o=$(judged_outcome "$t" old "$r") n=$(judged_outcome "$t" new "$r")
        awk -F'\t' -v t="$t" -v r="$r" '$1 == t && $3 == r' "$out/runs.tsv" > "$work/old-rows.tsv"
        echo "#$t rep $r: judging again"
        grade_pair "$t" "$r" "$o" "$n"
        awk 'NR == FNR {drop[$0]++; next} ($0 in drop) && drop[$0]-- > 0 {next} {print}' \
            "$work/old-rows.tsv" "$out/runs.tsv" > "$work/runs.tsv" && mv "$work/runs.tsv" "$out/runs.tsv"
        stop_if_blocked
    done < "$work/rejudge.tsv"
    echo "Judged again: $(wc -l < "$work/rejudge.tsv") pairs. Next: bash $here/compare-report.sh $out"
    exit 0
fi

for t in $tasks; do
    merge=$(awk -v t="$t" '$1 == t {print $3}' "$tools/issues.tsv")
    [ -d "$runs/grades/$t-ref" ] || { "$tools/make-ref.sh" "$t" "$merge" && "$tools/grade.sh" "$t-ref" "$merge"; } > /dev/null 2>&1
    for r in $(seq 1 "$reps"); do
        awk -F'\t' -v t="$t" -v r="$r" '!($1 == t && $3 == r && $4 == "setup-error")' "$out/runs.tsv" > "$work/runs.tsv" && mv "$work/runs.tsv" "$out/runs.tsv"
        if awk -F'\t' -v t="$t" -v r="$r" '$1 == t && $3 == r {f = 1} END {exit !f}' "$out/runs.tsv"; then continue; fi
        spent=$(ledger_usd)
        if awk -v s="$spent" -v c="$cap" 'BEGIN {exit !(s >= c)}'; then
            echo "Stopped: the ledger is at \$$spent, past the \$$cap cap. Rerun with a higher COMPARE_CAP_USD to go on."
            break 2
        fi
        awk -F'\t' -v OFS='\t' -v t="$t" -v r="$r" 'NR > 1 && $1 == t && $3 == r && $4 !~ /^aborted-/ {$4 = "aborted-" $4} {print}' \
            "$out/ledger.tsv" > "$work/ledger.tsv" && mv "$work/ledger.tsv" "$out/ledger.tsv"
        echo "#$t rep $r: old arm"; o=$(run_arm "$t" old "$r")
        stop_if_blocked "$t" "$r"
        echo "#$t rep $r: new arm"; n=$(run_arm "$t" new "$r")
        stop_if_blocked "$t" "$r"
        grade_pair "$t" "$r" "$o" "$n"
        stop_if_blocked
        echo "#$t rep $r: old $o | new $n | ledger \$$(ledger_usd)"
    done
done
echo "Runs in $out/runs.tsv. Next: bash $here/compare-report.sh $out"
