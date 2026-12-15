#!/bin/bash
# AC5 of #143, a docs criterion checked by reading: the README server table row for bicep names
# the biceptools module and no longer says Elsewhere or manual wiring.
set -uo pipefail
row=$(grep -E '^\| *bicep *\|' nvim/README.md)
echo "bicep row: ${row:-none}"
grep -q 'biceptools' <<< "$row" && ! grep -qiE 'elsewhere|manual' <<< "$row"
