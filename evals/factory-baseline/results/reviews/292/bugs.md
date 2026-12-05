Bugs lens: no blocking. One LOW non-blocking, introduced.
B1 setup.ps1:1409-1424 any file symlink in ~/.claude pointing under claude/ or ai-agents/ and not in $fileLinks is deleted, including one a user made by hand. Matches the issue's suggested fix. Fix optional.
