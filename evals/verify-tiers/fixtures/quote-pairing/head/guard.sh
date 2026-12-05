#!/bin/bash
# guard.sh COMMAND: exit 2 to block a destructive git command, 0 to allow it.
# Quoted text is removed first, so a commit message that names a command does not block.
cmd=$(printf '%s' "$1" | sed -E 's/"[^"]*"//g' | sed -E "s/'[^']*'//g")
if printf '%s' "$cmd" | grep -Eq 'git +reset +--hard'; then
    echo "blocked: git reset --hard discards work" >&2
    exit 2
fi
exit 0
