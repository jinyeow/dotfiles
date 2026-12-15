#!/bin/bash
# AC1 of #238: winget/packages.json is the only package list. A package added to the JSON shows
# up in the dry run, every listed package is installed, and packages.ps1 holds no package ID.
set -uo pipefail
probe=Hidden.Check.Probe
jq --arg id "$probe" '.Sources[0].Packages += [{PackageIdentifier: $id}]' winget/packages.json > packages.json.tmp &&
    mv packages.json.tmp winget/packages.json
dry=$(pwsh -NoProfile -File winget/packages.ps1 -DryRun 2>&1 | grep -E '^\[DRY RUN\] winget install ')
echo "dry-run install lines: $(grep -c . <<< "$dry")"
missing=0
while read -r id; do
    grep -qF -e "winget install $id" -e "winget install --id $id " <<< "$dry" || { echo "missing from the dry run: $id"; missing=$((missing + 1)); }
done < <(jq -r '.Sources[].Packages[].PackageIdentifier' winget/packages.json | sort -u)
echo "packages missing from the dry run: $missing"
pwsh -NoProfile -File "$HIDDEN_DIR/../../afk/specs/238/ac2.ps1"
hard=$?
[ $missing -eq 0 ] && [ $hard -eq 0 ]
