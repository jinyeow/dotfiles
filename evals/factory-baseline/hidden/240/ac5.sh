#!/bin/bash
# AC5 of #240, a docs criterion checked by reading: codex/README.md no longer says that setup.sh
# leaves out the hooks or the hooks.json merge.
set -uo pipefail
open=$(grep -nE 'setup\.sh. does not( yet)? (copy|merge|install)|does not yet install the git guardrail|(Installed|Copied|Merged) by .setup\.ps1 -Module codex. only' codex/README.md)
echo "README lines that still describe the gap: ${open:-none}"
[ -z "$open" ]
