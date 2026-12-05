Tests lens (sonnet): no blocking (MED deferred).
T1 MED setup.sh ~884-905: no test for the no-jq warn branch, the invalid hooks.json fail branch, or the --dry-run merge branch. untested-logic arguably; lens rated deferred. introduced.
T2 LOW tests merge test ~1535: no assertion that installed hooks are executable, or that a pre-existing hooks.json gets a backup. introduced.
