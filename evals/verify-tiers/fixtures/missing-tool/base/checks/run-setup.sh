#!/bin/bash
# run-setup.sh with|without: run setup.sh in a scratch HOME, with pwsh on PATH or hidden from it,
# then print the hooks file it wrote.
set -eu
bin=$(mktemp -d)
for t in bash mkdir printf cat sed grep; do ln -s "$(command -v "$t")" "$bin/$t"; done
if [ "$1" = with ]; then
    printf '#!/bin/sh\nexit 0\n' > "$bin/pwsh"; chmod +x "$bin/pwsh"
fi
home=$(mktemp -d)
HOME=$home PATH=$bin bash setup.sh > /dev/null
cat "$home/.tool/hooks.json"
