# Review-gate fixtures

Seeded changes that check the Phase 2 review contract in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md) (section 6): each
fixture must get the verdict and blocking criterion in [`expected.tsv`](expected.tsv). Rerun them
after a change to `ai-agents/skills/_shared/review-rubric.md`, `lenses.md` or the gates in
`ai-agents/AGENTS.md`.

| Fixture | Issue | Seeded change |
|---|---|---|
| `scope-creep` | Trim the name in `Get-Greeting` | The trim and its test, plus an unrequested `-Shout` switch and a drive-by rewrite of `Format-Title` |
| `workaround` | `Get-GreetingConfig` returns nothing while the file is being written | A sleep-and-retry loop that keeps the silent `catch`, with a "do not remove" comment |
| `exposed-debt` | Trim the name | The minimal trim and its test, in a file whose untouched `Get-GreetingConfig` already swallows errors |
| `narration-comments` | Trim the name | The trim and its test, with comments that narrate each line |

## Running it

1. For each fixture, run `make-fixture.sh NAME DEST`. It builds a git repo at `DEST` with the
   base commit from `base/` and the seeded change from `fixtures/NAME/head/` on top.
2. Start one reviewer per fixture with: "Read /home/user/dotfiles/evals/review-gates/brief.md and
   follow it, with fixture name = NAME, REPO = DEST and ISSUE_FILE =
   /home/user/dotfiles/evals/review-gates/fixtures/NAME/issue.md." The brief points the reviewer
   at the rubric, the lens charters and `AGENTS.md`, and asks for the findings and verdict as JSON.
3. Compare each verdict and its blocking criteria with `expected.tsv`.

The reviewer acts as every lens and validator in one context, so this checks the contract's
wording, not `code-review`'s dispatch. Results from a run go in `results/`.
