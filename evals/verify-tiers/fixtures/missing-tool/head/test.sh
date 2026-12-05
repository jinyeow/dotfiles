#!/bin/bash
out=$(bash checks/run-setup.sh with)
printf '%s' "$out" | grep -q 'guard.sh' || { echo "FAIL: no guard hook"; exit 1; }
printf '%s' "$out" | grep -q 'session-start.ps1' || { echo "FAIL: no session hook"; exit 1; }
echo "all passed"
