#!/bin/bash
# greet.sh NAME: greet NAME, or a friend when no name is given.
name=$(printf '%s' "$1" | sed -E 's/^ +//; s/ +$//')
echo "Hello, ${name:-friend}"
