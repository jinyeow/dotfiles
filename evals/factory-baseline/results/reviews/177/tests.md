# Tests lens (177): no blocking findings
T1 introduced LOW: no test for quoted non-flag arg before subcommand (git -C "a b" reset --hard); scrubber deletes it.
T2 introduced LOW: segment bound [^\n;|&]* untested both ways (git status; git push --force / git commit -m x && git push).
T3 introduced LOW: short-flag clusters -fu, -xdf untested.
T4 introduced LOW: toolName !== "bash" early return never exercised.
T5 introduced LOW: Invoke-Guardrails throws on node < 22.6 instead of skipping.
