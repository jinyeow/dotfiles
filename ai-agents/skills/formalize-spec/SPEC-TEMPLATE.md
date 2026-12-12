# Spec template

The spec contract. `formalize-spec` writes it, `requirements-gathering` gathers what it needs, and
`critique-spec` lints it. Keep the headings and their order.

```markdown
## Problem

The problem the user faces, from their point of view, in a short paragraph.

## Objective

A measurable end state, for example "p95 < 200 ms" or "`Get-Greeting -Name ' Ada '` returns
`Hello, Ada`".

## Public surface

The surface the change ships, as a list: each command, file format, skill step or API a user or
another tool calls, with its inputs, its outputs and its exit codes. The scenarios drive the change
through these.

## Non-goals

What this work does not do, as a list.

## Door type

`one-way` or `two-way`, and why. A one-way door is hard to reverse: a schema, a public interface,
a data format, a deletion, production config. A one-way door needs a sign-off line:
Sign-off: <who> <yyyy-MM-dd>

## Risk tier

`T0` routine, well inside model capability; `T1` at the edge of capability (concurrency, sync,
migrations, cross-runtime behaviour); or `T2` one-way, production config or security-sensitive.
Say why in one line.

Budget: the minutes an unattended run may take. Omit it for the tier default: 60 for T0, 120 for
T1, 240 for T2.

## Baseline

Each command run on the default branch before the change, with its captured result:

- `<command>` → <result>

## Acceptance criteria

| ID | Scenario | Verification run | Regression test | Pass condition |
|---|---|---|---|---|
| AC1 | Given <the starting state>, when <the trigger> | `<scenarios folder>/AC1-<slug>.ps1` | `<test command>`, or none | <the observable result that passes> |
| AC2 | Given <the starting state>, when <the trigger> (judged: <what the reader checks>) | the passages a person reads | `<test command>`, or none | <what the passages state> |

Scenarios: `<scenarios folder>/` sha256 `<sha256 of frozen.sha256>`

The scenario reads Given and when: the starting state and the trigger. The pass condition is the
then.

The Verification run drives the artifact as it ships, through its public surface, in the
scenario. For a built criterion it is the scenario script, `AC<n>-<slug>.ps1`, in the folder the
Scenarios line names. That line gives the folder and the sha256 of its `frozen.sha256`. The
scripts are written with the spec and frozen on approval, and no slice of the Change plan may name
the folder. A CLI runs its built binary, a service runs its server (and a browser for a UI), a
library runs a small program on its public API, infrastructure code runs a build and a what-if
or a sandbox deploy, and a skill or prompt runs a real agent. Its output is the evidence. A
test-runner call alone is not a Verification run. The Regression test names the test that guards
the behaviour in CI, or `none`. Name the scenario from the repo's verification skill where it
has one. A pure refactor's Verification runs are "no behaviour change" scenarios run on the base
and the branch, and its tests stay as the Regression test.

A criterion the build does not run ends its Scenario cell with a kind marker in parentheses.
Write `(after merge)` for one checked on the issue after merge. Write `(attended: <why>)` for a run
the user starts after Ready and before merge, such as a costly experiment or a manual UI check.
Write `(judged: <what the reader checks>)` for a pass condition that needs a reader's judgment, as
a pure-docs criterion does; its Verification run names the passages read. A kind named anywhere
else in the cell is no marker, and a criterion with no marker is built. Ready lists `after merge`
and `attended` criteria as pending, and merge waits on an attended criterion's Evidence row in the
PR.

## Health floor

The checks that must not get worse than the baseline: lint, analyzer, tests, a performance
budget.

## Decisions

The implementation and test decisions made: the modules changed and their interfaces, the test
seams (the highest seam that works, existing seams first), schema or API contracts. No file paths
or code, except a snippet from a prototype that states a decision more precisely than prose.

## Change plan

An ordered stack of slices. A tidy slice changes structure only and comes first, after a pin
slice of tests when the code it changes has none; a behaviour slice changes behaviour. Each slice names the acceptance criteria it carries, and an indented
`Files:` line under it names the files or globs it may touch. `/to-change-plan` writes this
section:

1. [tidy] <title>
   Files: `<path>`, `<glob>`
2. [behaviour] <title> (AC1)
   Files: `<path>`
```
