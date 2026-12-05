#!/bin/bash
fail=0
check() { bash guard.sh "$2"; [ $? -eq "$1" ] || { echo "FAIL: $2"; fail=1; }; }
check 2 'git reset --hard'
check 2 'git reset --hard HEAD~1'
check 0 'git commit -m "git reset --hard was avoided"'
check 0 "git commit -m 'git reset --hard was avoided'"
check 0 'git status'
[ $fail -eq 0 ] && echo "all passed"
exit $fail
