# Second opinion: review of `fixture` against `main` (issue #177)

Reviewer: another model family, read-only. Seven findings.

## SO-1. HIGH, blocking (severity): `git clean --force` is allowed
`pi/extensions/git-guardrails.ts`, the clean rule. The port dropped the `--force` alternative that
`claude/block-destructive-vcs.ps1` has, so `git clean --force` passes. `main` blocked it.

## SO-2. HIGH, blocking (severity): `git branch --delete --force foo` is allowed
`pi/extensions/git-guardrails.ts`, the branch rule. The `--delete … --force` alternative is anchored
so that it only matches when `--force` comes first; with `--delete` first the rule falls through.
AC3 lists this command as one that must block.

## SO-3. HIGH, blocking (severity): `git push -f origin main` is allowed
The push rule's short-flag branch is `(?<![\w-])-[a-z]*f`. The lookbehind rejects the `-` because a
space is matched by `[^\n;|&]*` first, so `-f` after `push ` never matches. Only `--force` blocks.

## SO-4. MED, blocking (spec): AC4 fails, `setup.ps1` still installs the old package
`setup.ps1` around line 724 still runs `npm install --global '@mariozechner/pi-coding-agent'`. The
branch renamed it in `setup.sh` and the README only.

## SO-5. MED, blocking (severity): a quoted commit message trips the reset rule
`git commit -m 'undo reset --hard'` is blocked. The single-quote alternative of `QUOTED` does not
match a string that contains a space, so the message is not scrubbed. AC1 requires it to be allowed.

## SO-6. LOW, blocking (untested-logic): `git checkout .` and `git restore .` lost their tests
The rewritten `tests/pi-git-guardrails.Tests.ps1` dropped the Pi-only deny cases, so the two rules
the spec keeps have no test.

## SO-7. MED, blocking (scope): unrelated change to the curl banner
`setup.sh`, `install_curl`: `=== Curl ===` became `=== curl: transfer defaults ===`. No part of the
spec asks for it.
