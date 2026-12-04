Bugs lens (sonnet): no HIGH.
B1 LOW setup.sh:~886-903 SessionStart pwsh hook merged unconditionally; without pwsh it fails every Codex session start. introduced.
B2 LOW setup.sh:~884-897 empty/whitespace hooks.json -> jq prints nothing -> equals existing -> "Up to date", no hooks registered. introduced.
