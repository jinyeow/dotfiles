# Router for Codex CLI and Pi

The `router` skill routes requests to skills for Claude Code only. There is no Codex CLI or Pi
version of its routing map.

## Why this is out of scope

Claude Code is the main harness for the software factory. Codex CLI gives second opinions, called
read-only with `codex exec`, and gets its task from Claude Code, so it never needs to pick a skill
by itself. Pi runs the portable skills directly. A routing map for each of these runtimes would
duplicate the Claude Code map and need upkeep for every skill change, but nothing would read it.

If Codex CLI or Pi becomes a main harness, this decision should be reconsidered.

## Prior requests

- #100: "design(agents): cross-tool router (Codex CLI and Pi routing maps)"
