Security lens (opus): 1 blocking.
Sec1 MED (LOW likelihood, HIGH impact) blocking severity. setup.sh:889-902 empty hooks.json -> Up to date, no guardrails; whitespace-only -> writes bare newline, prints Merged. Ran the jq filter to show it. introduced.
Sec2 LOW setup.sh:886-887 without jq, guardrails copied but not registered; warn only. deferred. introduced.
