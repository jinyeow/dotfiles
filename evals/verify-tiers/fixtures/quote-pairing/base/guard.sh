#!/bin/bash
# guard.sh COMMAND: exit 2 to block a destructive git command, 0 to allow it.
if printf '%s' "$1" | grep -Eq 'git +reset +--hard'; then
    echo "blocked: git reset --hard discards work" >&2
    exit 2
fi
exit 0
