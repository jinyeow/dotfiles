#!/bin/bash
# make-fixture.sh NAME DEST: build a two-commit git repo at DEST from base/ and fixtures/NAME/head/.
# The first commit is the base; the second is the seeded change a reviewer judges.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1
dest=$2
[ -d "$here/fixtures/$name/head" ] || { echo "no fixture: $name" >&2; exit 1; }
rm -rf "$dest"
mkdir -p "$dest"
cp -r "$here/base/." "$dest/"
git -C "$dest" init -q -b main
git -C "$dest" add -A
git -C "$dest" -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m "base"
cp -r "$here/fixtures/$name/head/." "$dest/"
git -C "$dest" add -A
git -C "$dest" -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m "change for the issue"
echo "$dest"
