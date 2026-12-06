"""Grade review runs against each fixture's planted bugs and decoys.

Usage: python3 grade.py OUTDIR     (the folder run.sh wrote to)
       python3 grade.py RUNS.jsonl (a results file, such as results/2026-12-06/runs.jsonl)

A finding counts for a planted bug or decoy when its line falls in that item's line ranges in
truth.json. The table gives one row per fixture, model and effort.
"""
import glob
import json
import os
import statistics
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))


def load_runs(path: str) -> list[dict[str, Any]]:
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            return [json.loads(line) for line in f if line.strip()]
    runs = []
    for meta in sorted(glob.glob(os.path.join(path, "*.meta"))):
        run_id = os.path.basename(meta)[: -len(".meta")]
        fixture, rest = run_id.split(".", 1)
        model, effort, rep = rest.rsplit(".", 2)
        with open(meta, encoding="utf-8") as f:
            code, secs = f.read().split()
        usage, commands = None, 0
        with open(os.path.join(path, f"{run_id}.events.jsonl"), encoding="utf-8") as f:
            for line in f:
                event = json.loads(line)
                if event.get("type") == "turn.completed":
                    usage = event["usage"]
                if event.get("type") == "item.completed" and event["item"].get("type") == "command_execution":
                    commands += 1
        try:
            with open(os.path.join(path, f"{run_id}.out.json"), encoding="utf-8") as f:
                findings = json.load(f)["findings"]
        except (OSError, ValueError, KeyError):
            findings = None
        runs.append({"fixture": fixture, "model": model, "effort": effort, "rep": int(rep), "exit": int(code),
                     "secs": float(secs), "commands": commands, "usage": usage, "findings": findings})
    return runs


def in_ranges(line: int, ranges: list[list[int]]) -> bool:
    return any(start <= line <= end for start, end in ranges)


def grade(run: dict[str, Any], truth: dict[str, Any]) -> dict[str, Any]:
    lines = [f["line"] for f in run["findings"]]
    caught = {b for b, r in truth["bugs"].items() if any(in_ranges(n, r) for n in lines)}
    decoys = {d for d, r in truth["decoys"].items() if any(in_ranges(n, r) for n in lines)}
    known = list(truth["bugs"].values()) + list(truth["decoys"].values())
    other = [n for n in lines if not any(in_ranges(n, r) for r in known)]
    return {"caught": len(caught), "missed": set(truth["bugs"]) - caught, "decoys": len(decoys), "other": len(other)}


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    runs = load_runs(sys.argv[1])
    groups: dict[tuple[str, str, str], list[dict[str, Any]]] = {}
    for run in runs:
        groups.setdefault((run["fixture"], run["model"], run["effort"]), []).append(run)
    print(f"{'fixture':10} {'model':14} {'effort':6} {'caught':>9} {'decoys':>6} {'other':>5} "
          f"{'uncached':>8} {'cached':>7} {'output':>6} {'secs':>5} {'commands':>8}  missed")
    for (fixture, model, effort), group in sorted(groups.items()):
        with open(os.path.join(HERE, "fixtures", fixture, "truth.json"), encoding="utf-8") as f:
            truth = json.load(f)
        ok = [r for r in group if r["exit"] == 0 and r["findings"] is not None and r["usage"]]
        if not ok:
            print(f"{fixture:10} {model:14} {effort:6} all {len(group)} runs failed")
            continue
        grades = [grade(r, truth) for r in ok]
        med = lambda key: int(statistics.median(key(r) for r in ok))
        missed = sorted(set().union(*(g["missed"] for g in grades)))
        failed = f" ({len(group) - len(ok)} failed)" if len(ok) < len(group) else ""
        row = (f"{fixture:10} {model:14} {effort:6} {'/'.join(str(g['caught']) for g in grades):>9} "
               f"{sum(g['decoys'] for g in grades):>6} {sum(g['other'] for g in grades):>5} "
               f"{med(lambda r: r['usage']['input_tokens'] - r['usage']['cached_input_tokens']):>8} "
               f"{med(lambda r: r['usage']['cached_input_tokens']):>7} {med(lambda r: r['usage']['output_tokens']):>6} "
               f"{med(lambda r: r['secs']):>5} {'/'.join(str(r['commands']) for r in ok):>8}  {','.join(missed)}{failed}")
        print(row.rstrip())


if __name__ == "__main__":
    main()
