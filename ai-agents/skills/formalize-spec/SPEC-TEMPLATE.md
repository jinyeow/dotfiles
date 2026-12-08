# Spec template

The spec contract. `formalize-spec` writes it, `requirements-gathering` gathers what it needs, and
`critique-spec` lints it. Keep the headings and their order.

```markdown
## Problem

The problem the user faces, from their point of view, in a short paragraph.

## Objective

A measurable end state, for example "p95 < 200 ms" or "`Get-Greeting -Name ' Ada '` returns
`Hello, Ada`".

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

| ID | Scenario | Command or surface | Pass condition |
|---|---|---|---|
| AC1 | Given <the starting state>, when <the trigger> | `<fixture setup>`; `<the real tool's command>`, or the surface a person checks | <the observable result that passes> |

The scenario reads Given and when: the starting state and the trigger. The pass condition is the
then.

The command or surface is the verification: a run of the real tool, built the way it ships, from
a fresh fixture, with the setup and the command written out so anyone can rerun it from the spec.
For a UI, it is the surface a person checks. A test filter may follow it as the regression guard,
but a test run on its own does not verify the criterion.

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
