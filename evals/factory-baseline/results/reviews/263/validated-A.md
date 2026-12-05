C1 CONFIRMED MED/MED blocking severity introduced. Repro: head hook allows claude.ai/claude.com lines (exit 0); base blocks.
C2 CONFIRMED but by design (spec exempts only CLAUDE.md and .claude/ paths): not a finding.
C3 CONFIRMED MED/LOW blocking spec (AC "prints each matching line with its file name") introduced. pre-commit:103 quoted header printed raw.
C4 CONFIRMED LOW/MED none pre-existing. pre-commit:108 and commit-msg:143 treat grep exit 2 as no match (fail open).
