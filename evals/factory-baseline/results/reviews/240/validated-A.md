C1 CONFIRMED LOW lik/HIGH impact, blocking severity, introduced. Repro: empty hooks.json -> "Up to date", 0 bytes; whitespace -> backup + bare newline + "Merged".
C2 CONFIRMED MED/MED, blocking severity, introduced. Repro: no jq -> WARN, exit 0, scripts copied, hooks.json absent.
C3 CONFIRMED MED/LOW, none, introduced. SessionStart pwsh hook registered without pwsh (follows install_claude practice).
C4 PARTIAL LOW/MED, blocking untested-logic, introduced: no-jq and invalid-JSON branches untested; dry-run guard only caught on a fresh HOME, a dry run that writes into an existing ~/.codex/hooks.json is not caught.
