#!/bin/bash
# Builds a git repo at DEST with the fixture's base commit and its change on top.
# Usage: make-fixture.sh NAME DEST
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
name=$1 dest=$2
src="$here/fixtures/$name"
[ -d "$src" ] || { echo "no fixture: $name" >&2; exit 1; }
[ ! -e "$dest" ] || { echo "already exists: $dest" >&2; exit 1; }
mkdir -p "$dest"
git -C "$dest" init -q -b main
git -C "$dest" config user.email eval@example.invalid
git -C "$dest" config user.name eval
cp -r "$src/base/." "$dest/"
git -C "$dest" add -A
git -C "$dest" commit -qm base
cp -r "$src/head/." "$dest/"
git -C "$dest" add -A
git -C "$dest" commit -qF "$src/message.txt"
