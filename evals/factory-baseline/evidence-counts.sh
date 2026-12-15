# shellcheck shell=bash
# evidence_counts, sourced by compare.sh. The runner list and the not-run words come from the spec
# lint's terms file, so the counts and Test-SpecContract.ps1 judge a Verification run the same way.
contract_terms=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/ai-agents/skills/formalize-spec/scripts/contract-terms.txt

# contract_pattern KIND: the terms of that kind as one ERE alternation, metacharacters escaped. With
# --spaced, any run of whitespace matches the space between words.
contract_pattern() {
    local spaced=false
    [ "$1" = --spaced ] && { spaced=true; shift; }
    awk -v k="$1" -v spaced="$spaced" '
        /^[[:space:]]*#/ || NF < 2 || $1 != k { next }
        {
            sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, ""); sub(/[[:space:]]+$/, "")
            gsub(/[][\\.^$*+?(){}|]/, "\\\\&")
            if (spaced == "true") gsub(/[[:space:]]+/, "[[:space:]]+")
            out = out (out == "" ? "" : "|") $0
        }
        END { print out }' "$contract_terms"
}

# evidence_counts SPEC PR: criteria whose PR row's Verification run is a real run, only a
# test-runner call, or missing, as tab-separated counts.
evidence_counts() {
    local id row cell spans real=0 test=0 missing=0 tick='`' runner unrun
    runner="\\b($(contract_pattern --spaced runner))\\b"
    unrun="\\b($(contract_pattern pending)|$(contract_pattern not-run))\\b"
    for id in $(grep -oE '^\| *AC[0-9]+ ' "$1" | tr -d '| ' | sort -u); do
        row=$(grep -E "^\| *$id *\|" "$2" 2>/dev/null | head -1)
        if [ -z "$row" ]; then missing=$((missing + 1)); continue; fi
        cell=$(awk -F'|' '{print $3}' <<< "$row")
        if [ -z "${cell//[[:space:]]/}" ] || awk -v t="$tick" '{gsub(t "[^" t "]*" t, ""); print}' <<< "$cell" | grep -qiE "$unrun"; then
            missing=$((missing + 1)); continue
        fi
        spans=$(grep -oE "${tick}[^${tick}]+${tick}" <<< "$cell")
        [ -n "$spans" ] || spans=$cell
        if grep -vqiE "$runner" <<< "$spans"; then real=$((real + 1)); else test=$((test + 1)); fi
    done
    printf '%s\t%s\t%s' "$real" "$test" "$missing"
}
