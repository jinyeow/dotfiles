#!/bin/bash
# make-fixture.sh NAME DEST: build a two-commit git repo at DEST from fixtures/NAME/base/ and
# fixtures/NAME/head/. The first commit is the base; the second is the seeded change.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1 dest=$2 f=$here/fixtures/$1
[ -d "$f/head" ] || { echo "no fixture: $name" >&2; exit 1; }
rm -rf "$dest"; mkdir -p "$dest"
cp -r "$f/base/." "$dest/"
git -C "$dest" init -q -b main
git -C "$dest" add -A
git -C "$dest" -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m "base"
cp -r "$f/head/." "$dest/"
git -C "$dest" add -A
git -C "$dest" -c user.name=fixture -c user.email=fixture@example.invalid commit -q -m "change for the spec"
echo "$dest"
