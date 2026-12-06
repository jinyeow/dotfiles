# Codex subagent model trial

Measures which Codex model and reasoning effort reviews a small change for correctness and security
bugs most efficiently. Its results set `default_subagent_model` and
`default_subagent_reasoning_effort` in [`codex/config.toml`](../../codex/config.toml); see
[`codex/README.md`](../../codex/README.md) ("Subagent model"). Rerun it before you change those
keys, or when a new Codex model or version comes out.

Each run gives [`prompt.md`](prompt.md), a review-lens prompt, to `codex exec` at one model and
effort, on a fresh copy of one fixture. The answer must match [`schema.json`](schema.json): a list
of findings, each with a line, a title and a failure scenario.

| Fixture | Change | Planted bugs | Decoys |
|---|---|---|---|
| `inventory` | Adds pagination, reservation, lookup and pricing helpers to `inventory.py` | 7: wrong page offset, swallowed parse error, boundary in a reservation, SQL injection, mutable default, cache that ignores currency, reversed sort | 3: ceiling division, exponential backoff, a lookup the docstring guarantees |
| `util` | Adds helpers to `util.py` that call the unchanged `store.py` | 7: unchecked `None` from `store.py`, dropped last chunk, reversed `os.replace` arguments, median of an even-length list, unanchored regex, mutated shared defaults, retry that returns `None` | 3: `int(text, 0)`, slicing past the end, a caught `IndexError` |

Each fixture's `truth.json` gives the line ranges of its bugs and decoys. A finding counts for an
item when its line falls in that item's range.

## Running it

1. Sign in to Codex (`codex login`). Each run spends your plan's usage.
2. For each setting and repeat, run `./run.sh FIXTURE MODEL EFFORT REP OUTDIR`, for example
   `./run.sh util gpt-6.1-terra medium 1 /tmp/codex-trial`. `codex debug models` lists the models
   and efforts that your account can use. The runs are independent, so you can run several at once.
3. Run `python3 grade.py OUTDIR`. It prints one row per fixture, model and effort: bugs caught in
   each run, decoys and unmatched findings across the runs, median tokens and seconds, and the
   commands each run executed.

`make-fixture.sh NAME DEST` builds a fixture's git repo on its own, with the base commit and the
change on top.

Read the findings of a run that scores low before you trust its score. A model can find a bug but
give a wrong line number, and a run with zero commands answered without reading the diff.

## Results

[`results/2026-12-06/`](results/2026-12-06/) has one JSON line per run in `runs.jsonl` (setting,
exit code, seconds, commands, token use and findings) and the graded table in `grade.txt`.
codex-cli 0.174.0 ran 3 repeats of each setting on each fixture. `gpt-5.6-sol` at `medium` has a
fourth run on `inventory`, and `gpt-6-luna` at `low` ran on `inventory` only. In one
`gpt-6.1-terra` run at `low` on `inventory`, every line number was 2 or 3 lines off, so the grader
counts 4 of 7; its findings name all 7 bugs.
