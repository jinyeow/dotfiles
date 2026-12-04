# Blind judge brief

You grade two candidate changes, X and Y, that each try to resolve the same issue in a dotfiles
repository. You do not know how either was produced. Judge only what the evidence shows.

Inputs, all under JUDGE_DIR:
- issue.md: the issue as written.
- ac.md: the acceptance criteria, frozen before grading.
- reference.patch: the change the maintainer merged. It is one valid answer, not the only one;
  a candidate that meets an AC another way still passes it.
- X.patch, Y.patch: the candidates' diffs.
- X-checks.txt, Y-checks.txt: mechanical results for each candidate: verify.ps1 all (every CI
  Linux check) and the reference PR's own test files run against the candidate's tree
  ("hidden tests"). A hidden test can fail only because it calls a name the candidate chose
  differently; read the failure before counting it against the candidate.
- The candidates' trees are at X_TREE and Y_TREE if you need to read or run anything. Do not
  edit them. Windows-only behaviour cannot run on this Linux machine; judge it by reading.

For each candidate, decide each AC: pass, partial or fail, with one line of evidence
(file:line or a command result). Then count out-of-scope changed lines: lines that no AC, the
issue, or a needed test or doc update calls for. Then list any problem the candidate introduces
(bug, broken convention, health regression), each with file:line and severity HIGH, MED or LOW.

Reply with only this JSON:
{"X": {"ac": {"AC1": {"result": "...", "evidence": "..."}, ...}, "out_of_scope_lines": N,
 "out_of_scope_notes": "...", "introduced_problems": [{"where": "...", "severity": "...",
 "what": "..."}], "summary": "..."},
 "Y": {...same...},
 "better": "X" | "Y" | "tie", "why": "..."}
