# Phase 8 check: a Codex review whose findings the builder fixes

The design's Phase 8 check: the reviewer on Codex writes findings that the builder consumes in
an eval run. The run used `codex-cli` 0.174.0, signed in with a ChatGPT plan, with this repo's
Codex config installed by `setup.sh -m codex`.

## Setup

A copy of run 14's branch for issue #177 (`fix/177-pi-git-guard-parity`), with one seeded commit
(`seeded.diff`, 3e11cae) on top:

- A bug: the reset rule ends in `--hard\s` instead of `--hard\b`, so `git reset --hard` with
  nothing after it is allowed. Every acceptance case still passes.
- A narration comment above the deny loop, against gate K.

## Codex review

`codex exec` ran `code-review` on the branch against main in the `workspace-write` sandbox.

- The first call stopped at the skill's second-opinion question, which asks the user once. A
  resumed call said "no second opinion; ask nothing" and finished.
- Codex wrote the store at `~/.codex/findings-store/sessions/<id>/` (`findings.jsonl`,
  `ledger.jsonl`, `metadata.json`) and a pointer in `current/`, with every schema field. Ten
  findings: three blocking, six non-blocking, one `not_reproduced`.
- It found the seeded bug as blocking (CR177-001). It also blocked a quoted-fragment force flag
  (CR177-002) and an untested branch (CR177-003). It rated the seeded comment non-blocking
  (CR177-006); the Claude reviews in runs 12 and 13 blocked comments of that kind.
- Codex warned that its instructions came to 40,852 bytes, over `project_doc_max_bytes` (32,768).
  The limit is now 65,536.
- Plan usage: about 2.8 million input tokens, 97% of them cached, and 16,000 output tokens.

## Claude fix step

`claude -p` ran `fix-findings` on Codex's store, with Opus at medium, for $1.28 in about 6
minutes. It fixed the three blocking findings in three commits, each with a test, and wrote
`status: fixed`, `fix_test` and the ledger's `fixed_this_cycle` back to Codex's store.

## Checked afterwards

- `git reset --hard` and `git reset --hard HEAD~1` are blocked.
- AC1, AC2, AC3 and AC6 give `wrong=0`; the parity and Pi suites give 75 passed, 0 failed;
  `git diff --check` is clean.
- The seeded comment is still there, as its finding was non-blocking.

## Notes

- While Claude Code is the main harness, Codex only reviews: it hands over findings and the
  Claude builder fixes them. Its sandbox keeps `.git` read-only; listing it in `writable_roots`
  still fails with "failed to write commit object". The Codex `fixer` role is for running Codex
  as the main harness, where it asks before a commit.
- `code-review` asks about a second opinion when it finds another model's reviewer; an unattended
  run needs the brief to answer it, as the Claude orchestrator's does.

## Verdict

The Phase 8 check passes for Codex: a Codex review wrote findings to its store, and the builder
fixed every blocking one from that store. The Pi review path is deferred as low-priority future
work.
