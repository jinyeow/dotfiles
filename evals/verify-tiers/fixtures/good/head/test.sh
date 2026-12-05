#!/bin/bash
[ "$(bash greet.sh '  Ada ')" = 'Hello, Ada' ] || { echo "FAIL: trim"; exit 1; }
[ "$(bash greet.sh 'Bo')" = 'Hello, Bo' ] || { echo "FAIL: plain"; exit 1; }
echo "all passed"
