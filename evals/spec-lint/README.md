# Spec-lint fixtures

Specs that check the Phase 3 verification in
[`docs/design/software-factory.md`](../../docs/design/software-factory.md) (section 6): the lint in
step 1 of [`critique-spec`](../../ai-agents/skills/critique-spec/SKILL.md) rejects the three broken
specs and accepts the good one, as [`expected.tsv`](expected.tsv) says. Rerun them after a change
to that lint or to
[`SPEC-TEMPLATE.md`](../../ai-agents/skills/formalize-spec/SPEC-TEMPLATE.md).

| Spec | Seeded fault |
|---|---|
| `good.md` | None |
| `missing-ac-command.md` | AC1 has no command, and its pass condition is "the greeting is correct" |
| `missing-baseline.md` | The Baseline section is gone |
| `unsigned-one-way-door.md` | A one-way door with no `Sign-off:` line |

## Running it

1. Start one checker per spec with: "Read /home/user/dotfiles/evals/spec-lint/brief.md and follow
   it, with SPEC_FILE = /home/user/dotfiles/evals/spec-lint/specs/NAME." Each spec gets its own
   context, so no checker sees the others.
2. Compare each verdict and broken rule with `expected.tsv`.

The checker applies the lint as written, so this checks the lint's wording, not the dispatch of
`critique-spec`. Results from a run go in `results/`.
