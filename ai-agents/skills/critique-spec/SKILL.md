---
name: critique-spec
description: Lint a spec against the spec contract (acceptance criteria with commands and pass conditions, a baseline, sign-off for a one-way door, a change plan that carries every criterion), then stress-test the spec and its change plan against the project's domain model before any code is written — terminology drift, wrong bounded context, ADR contradictions, bad dependency edges, reinvented concepts, workarounds a reshape would remove. Then rechecks the spec's scenarios and asks the user to approve the spec; on their yes it freezes the scenarios as the first commit of the build branch and labels the spec `ready-for-agent`. Use after to-change-plan and before implement, on a spec and its change plan or a ticket set, or when the user asks to critique, lint, pressure-test, or sanity-check a spec or plan.
metadata:
  status: trial
---

# Critique Spec (pre-implementation)

Lint a spec against the spec contract, then stress-test it against the project's domain model
before any code is written. This skill produces rejections and pushbacks, not suggestions — it
never gold-plates a plan that is already sound.

Silence is the expected outcome. A plan that speaks the canonical language and respects the
documented decisions gets a one-line "No objections." Do not manufacture concerns to look
thorough.

"The plan" is the spec and change plan that came out of `formalize-spec` and `to-change-plan` (the
main chain runs this skill between `to-change-plan` and `implement`), a set of tickets already on the tracker,
or whatever the user pastes in standalone.

## Process

### 1. Lint the spec

Lint the spec against [the spec template](../formalize-spec/SPEC-TEMPLATE.md) before any critic
runs: save it to a file and run
`pwsh -NoProfile -File ../formalize-spec/scripts/Test-SpecContract.ps1 -Path <file> -RequireChangePlan`
(the path is relative to this skill's folder). It prints each rule the spec breaks with the
section and the text at fault, or `Lint: pass.`. If the script cannot run (no PowerShell 7, or an
execution policy blocks it), check the rules below yourself and say so; do not bypass the policy.
Reject the spec when any of these hold, and list every rule it breaks with the section and the
text at fault:

- A template section is missing or empty, the Public surface and the Change plan included.
- The criteria table is not `| ID | Scenario | Verification run | Regression test | Pass condition |`.
- The line ``Scenarios: `<folder>/` sha256 `<sha256 of frozen.sha256>` `` is missing under the
  criteria table.
- A built criterion's Verification run is not its scenario script, `AC<n>-<slug>.ps1` in the
  Scenarios folder. A criterion is built unless its Scenario cell ends with a kind marker:
  `(after merge)`, `(attended: <why>)` or `(judged: <what the reader checks>)`.
- An acceptance criterion has no ID, no scenario, no Verification run, no Regression test (a
  command, or `none`), or no pass condition. "Works", "is correct" or "as expected" is not a pass
  condition: it names no observable result.
- A Verification run is only a test-runner call (`dotnet test`, `Invoke-Pester`, `npm test`,
  `pytest`, `go test`, `cargo test`), except for a `judged` criterion.
- A scenario does not read "Given <state>, when <trigger>".
- The baseline is missing, or lists a command with no captured result.
- The door type is neither `one-way` nor `two-way`, or gives no reason.
- A one-way door has no `Sign-off:` line naming who signed it off and the date.
- The risk tier is not `T0`, `T1` or `T2`, or gives no reason.
- A Change plan line is not a slice in the form `N. [kind] title (AC IDs)` with kind `pin`,
  `tidy`, `behaviour` or `cleanup`, or the slices are not numbered 1 to N in order.
- A pin slice is not followed by the tidy slice it pins.
- A slice has no indented `Files:` line naming the files or globs it may touch.
- A slice's `Files:` line names the scenario folder. No slice may change a frozen scenario.
- A slice names an acceptance criterion ID the spec does not have.
- An acceptance criterion is carried by no slice.

A spec that breaks a Change plan rule goes back to `to-change-plan`. Any other rejected spec goes
back to `formalize-spec` to fill the gaps; for a gap only the user can close
(a sign-off, a pass condition nobody agreed), ask them. Do not run the critic on a rejected spec.
A spec that passes every rule gets one line: `Lint: pass.`

Without a spec (tickets or a plan pasted on their own), skip the lint, say so in one line, and go
on to step 2.

### 2. Load the domain model

Read only what exists; skip missing files silently — don't flag them or offer to create them.
Look for `GLOSSARY.md` (or `GLOSSARY-MAP.md` plus each context's own `GLOSSARY.md`, per
[domain-modeling](../domain-modeling/SKILL.md#file-structure)) and `docs/adr/`.

If neither exists, say so in one line and stop — there is no domain model to critique against.

### 3. Spin up one read-only domain critic

Dispatch a single isolated, read-only subagent with the plan verbatim and the files from step 2.
It returns pushbacks as text and edits nothing. Isolating it keeps the critique out of the
planning session's context. Its brief:

Fire only on a genuine conflict, one of:

- **Terminology drift** — the plan names a concept differently from the glossary/`GLOSSARY.md`, or
  reuses a canonical term for a new meaning.
- **Wrong bounded context** — work placed in the wrong context, or a unit that straddles a
  documented boundary.
- **Contradicts an ADR** — reverses a recorded decision and the friction is real enough to reopen
  it. Cite `ADR-NNNN`.
- **Bad dependency edge** (ticket set) — a "blocked by" edge crosses a context boundary the wrong
  way, two "independent" tickets share a domain concept, or a ticket is mis-scoped (an epic, or
  several tickets dressed as one).
- **Reinvents a named concept** — introduces a new abstraction for something the domain model
  already names.
- Fits around a design it should reshape: the plan adds a special case, flag, adapter or second
  path to get past the current design. Or it cuts or stages a capability the spec asks for, or
  defers part of it to "later" with no real boundary forcing the split. Cite the ticket and the
  workaround, and sketch the reshape that removes it. Effort is no reason to keep the fit. An
  ADR, an external contract or persisted data is, so don't fire when the plan or an ADR names
  one. This is the one check not anchored in the domain model.

For each, return: **What** (the ticket/decision in question), **Conflicts with** (the exact
term / `GLOSSARY.md` section / `ADR-NNNN`), **Why it matters** (concrete cost, not taste),
**Suggested resolution**.

Example pushback: "Ticket 3 calls it `archiveOrder`, but the glossary defines archiving as
retention only — this ticket also stops billing, which is Cancellation. Rename to `cancelOrder`
so the code matches the domain, or the two concepts will blur across the codebase."

A deliberately deferred decision the plan already marks as such (a stated placeholder, an
explicit TBD) is not a gap to flag — the user chose to defer it. Fire on it only if the
placeholder itself conflicts with the domain model: it contradicts an ADR, or it quietly
redefines a canonical term.

Out of scope for this critic: implementation quality, performance, tests, code style, "you could
also…" ideas — anything not anchored in the domain model, apart from the reshape check. Those
belong to `code-review`, which runs after implementation. With nothing anchored, the critic
returns exactly:
`No objections — the plan is consistent with the domain model.`

Every return, clean or not, ends with one evidence line:
`Checked: <the GLOSSARY.md files and ADRs it actually read, and any other files it opened>`. A
clean result with no evidence line is a pass that didn't happen. Re-run the critic.

### 4. Surface pushbacks — advisory, never blocking

Bring the pushbacks back into the planning session. The user resolves each their own way:

- **Accept** → amend the plan (rename, re-scope, fix the edge, move contexts) right there.
- **Dismiss** → drop it. If the dismissal rests on a load-bearing reason a future planner would
  need in order not to re-raise it, offer to record an ADR using
  [domain-modeling's ADR-FORMAT.md](../domain-modeling/ADR-FORMAT.md). Skip ephemeral ("not now")
  and self-evident reasons.

When a resolution sharpens a term, update `GLOSSARY.md` inline using
[domain-modeling's GLOSSARY-FORMAT.md](../domain-modeling/GLOSSARY-FORMAT.md).

If the critic returned "No objections," say so in one line and move on. Don't pad it.

### 5. Ask for approval

For a spec on the issue tracker or in a file, once the lint passes and every pushback is
resolved, recheck its scenarios before you ask:

1. The sha256 of the folder's `frozen.sha256` is the hash in the Scenarios line, and
   `sha256sum -c frozen.sha256` in the folder passes.
2. The Scenario runner, run on the default branch head, gives each scenario the row its `Base`
   line declares: `RED` for `red`, `PASS` for `same`.

A failed check sends the spec back to `formalize-spec`. Then ask the user to approve the spec for
building: name its objective, risk tier and number of slices, and say that approval lets an
unattended run build it. Without a yes, freeze nothing and add no label.
On their yes, add the `ready-for-agent` label to an issue, as `docs/agents/issue-tracker.md`
says, after you freeze the scenarios:

1. Freeze the scenarios as the first commit of the build branch `<type>/<id>-<slug>`: a
   conventional-commit type for the change, and the folder's `<id>-<slug>`. Create the branch
   as a ref only, with plumbing and a temporary index (`GIT_INDEX_FILE`). The base is the
   default branch head, or the branch tip when the branch already exists, as after an amendment:
   `git read-tree` the base, `git add -A` the scenario folder, `git write-tree`, then
   `git commit-tree <tree> -p <base> -m "test: freeze the scenarios for <id>-<slug>"` and
   `git update-ref refs/heads/<branch> <commit>`. Run these steps in one
   `pwsh -NoProfile -Command` that sets `$env:GIT_INDEX_FILE` first, so that a `pwsh` or `git`
   allow rule covers them: a shell command that starts with an environment variable matches
   neither. Check out nothing and create no worktree:
   `/implement` does that. When `git worktree list --porcelain` shows the branch checked out,
   freeze nothing, push nothing, keep the local folder and add no label: tell the user which
   worktree holds the branch, and ask them to remove it first.
2. Push the branch to origin. Once the push succeeds, delete the local scenario folder, which
   the branch now holds, so that a checkout of the branch does not stop on untracked files. Where
   `rm` is not allowed, run `pwsh -NoProfile -Command "Remove-Item -LiteralPath '<folder>' -Recurse -Force"`.

For a ticket set, skip this step: `to-change-plan` labels tickets.

`requirements-gathering` is a full interactive re-grill of the design; `critique-spec` is a
single-pass, silent-by-default gate — one critic, real conflicts only, then straight back to the
workflow.
