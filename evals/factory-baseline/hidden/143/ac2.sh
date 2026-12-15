#!/bin/bash
# AC2 of #143: the loaded user config has no bicep_lsp_path, and the README sample has none.
set -uo pipefail
# shellcheck source=evals/factory-baseline/hidden/143/nvim.sh
. "$HIDDEN_DIR/143/nvim.sh"
loaded=$(nvim_probe "" 'io.stdout:write(vim.json.encode({has_bicep_lsp_path = _G.user_config.bicep_lsp_path ~= nil}), "\n")')
echo "user_config after startup: $loaded"
readme=$(grep -n 'bicep_lsp_path' nvim/README.md)
echo "README lines naming bicep_lsp_path: ${readme:-none}"
jq -e '.has_bicep_lsp_path == false' <<< "$loaded" >/dev/null && [ -z "$readme" ]
