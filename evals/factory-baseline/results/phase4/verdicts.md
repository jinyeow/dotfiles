## #177
key: X=pipeline Y=builder
better: Y (builder). AC: X 6/6, Y 6/6. Out of scope: X 260, Y 5.
Y introduced: MED quote cross-pairing bypass (git-guardrails.ts:46-48), LOW clean -Xdf allowed, LOW node>=22.18 needed.
X introduced: MED unrequested change to the live Claude hook, LOW slow tests.
Review round 1 (single Sonnet reviewer): no findings, so no fix round. It missed the MED bypass.

## #263
key: X=builder Y=pipeline
better: X (builder). AC: X 5/5, Y 4 pass + 1 partial. Out of scope: X 2, Y 110.
X introduced: LOW C-quoted path header shown mangled, LOW commit-msg block lists no lines.
Y introduced: MED Claude.<letter> passes, LOW drops the \b contract, LOW widened fail-closed.
Review round 1: no blocking (one deferred LOW: unanchored .claude exemption), so no fix round.

## #240
key: X=builder Y=pipeline
better: Y (pipeline). AC: X 6/6, Y 6/6. Out of scope: X 0, Y 0.
X introduced: MED pwsh SessionStart hook registered when pwsh is absent, LOW no null guard in jq merge, LOW new jq dependency.
Y introduced: LOW long inline perl merge, LOW logs to stderr, LOW JSON::PP dependency.
Review round 1: one blocking (untested-logic: skip paths untested), fixed by the same builder in one tests-only commit; round 2: ready. Neither round found the MED.

## #292
key: X=builder Y=pipeline
better: X (builder). AC: X 4/4, Y 4/4. Out of scope: X 0, Y 9.
X introduced: LOW removal log omits the target. Hidden tests: X 40/0, Y one failure from a renamed function.
Review round 1: no blocking findings (one note), so no fix round.

