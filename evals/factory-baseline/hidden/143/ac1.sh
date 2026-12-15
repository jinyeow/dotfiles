#!/bin/bash
# AC1 of #143: with bicep-ls on PATH the config enables the bicep server with cmd bicep-ls on
# the bicep and bicep-params filetypes; without it, the server stays off.
set -uo pipefail
# shellcheck source=evals/factory-baseline/hidden/143/nvim.sh
. "$HIDDEN_DIR/143/nvim.sh"
fake=$(mktemp -d)
printf '#!/bin/sh\nexit 0\n' > "$fake/bicep-ls"
chmod +x "$fake/bicep-ls"
lua='local c = vim.lsp.config.bicep or {}; io.stdout:write(vim.json.encode({enabled = vim.lsp.is_enabled("bicep"), cmd = c.cmd or vim.NIL, filetypes = c.filetypes or vim.NIL}), "\n")'
with=$(nvim_probe "$fake:" "$lua")
without=$(nvim_probe "" "$lua")
rm -rf "$fake"
echo "bicep-ls on PATH: $with"
echo "bicep-ls absent: $without"
jq -e '.enabled == true and .cmd == ["bicep-ls"] and (.filetypes | index("bicep") != null and index("bicep-params") != null)' <<< "$with" >/dev/null &&
    jq -e '.enabled == false' <<< "$without" >/dev/null
