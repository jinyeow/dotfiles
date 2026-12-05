#!/bin/bash
# setup.sh: write the tool's hooks file under $HOME/.tool.
set -eu
mkdir -p "$HOME/.tool"
hooks='{"PreToolUse": ["bash ~/.tool/guard.sh"]'
printf '%s}\n' "$hooks" > "$HOME/.tool/hooks.json"
echo "wrote $HOME/.tool/hooks.json"
