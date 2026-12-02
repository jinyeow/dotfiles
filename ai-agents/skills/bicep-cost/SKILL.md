---
name: bicep-cost
description: "Estimate the monthly Azure cost of a Bicep template from retail list prices. Resolves the template with bicep snapshot, prices each resource from the public Azure Retail Prices API, asks once for usage assumptions (GB stored, executions, ingestion), and reports a table with a total, or the monthly change between two versions of the template (base branch versus this branch). Use when asked what a Bicep template, module or deployment would cost per month, or what a change does to the cost. Never deploys and never signs in to Azure."
metadata:
  author: justin
  version: "1.0.0"
---

# Bicep cost estimate

Answer "what would this Bicep cost per month?" with a table that someone can check: one row per
meter, the unit price, the quantity, the monthly cost, and every assumption behind it. The
numbers are pay-as-you-go retail list prices. They are not a bill, and they do not include
negotiated (EA/MCA) rates, reservations, savings plans or taxes.

The skill works offline apart from one public endpoint, `prices.azure.com`. It needs no Azure
sign-in, and it never deploys, runs `what-if` or reads a subscription.

## Prerequisites

- The Bicep CLI on `PATH`, in a version that has `bicep snapshot` (check with
  `bicep snapshot --help`).
  `setup.ps1 -Module bicep` checks it on Windows; `setup.sh -m bicep` installs it on Linux.
- PowerShell 7 to run `scripts/Get-BicepCost.ps1`. On a machine whose execution policy blocks
  downloaded or unsigned scripts, the script does not run until it is unblocked or signed in line
  with that machine's policy. Say so and stop; do not bypass the policy.

## 1. Resolve the template

`bicep snapshot` evaluates parameters, variables, loops and modules into the final list of
resources, which is what the price lookup needs. It takes a `.bicepparam` file and writes
`<name>.snapshot.json` next to it.

Never let it overwrite a snapshot that is already there: a repo that follows the `tdd` Bicep reference commits
`<name>.snapshot.json` as its regression baseline. Always work through a temporary parameters
file with a unique name in the template's folder (the `using` path must be relative), and delete
it and its snapshot afterwards.

- With a `.bicepparam`: copy it to `<folder>/.bicep-cost-<random>.bicepparam`.
- With only a `.bicep` file: create `<folder>/.bicep-cost-<random>.bicepparam` containing
  `using './<file>.bicep'` and a value for each parameter without a default. Ask the user for
  values you cannot infer, in one question.

```powershell
bicep snapshot <folder>/.bicep-cost-<random>.bicepparam --location <region>
```

Pass `--location` (and `--resource-group`, `--subscription-id` if the template uses them) when
the template reads `resourceGroup().location` or similar, or those values stay unresolved and
the affected resources come back as not priced. Ask the user for the target region if it is not
in the template or parameters.

If the build fails, report the compiler errors and stop.

## 2. Price it

```powershell
pwsh -NoProfile -Command "& '<skill>/scripts/Get-BicepCost.ps1' -SnapshotFile '<snapshot>' | ConvertTo-Json -Depth 6"
```

Add `-AssumptionsFile <path>` once you have assumptions (step 3), and `-Currency AUD` (any
three-letter code the API supports) when the user wants another currency. `<skill>` is this
skill's folder.

The result has `Lines`, `Total`, `Complete` and `MissingAssumptions`. Each line has a basis:

| Basis | Meaning |
|---|---|
| `fixed` | Quantity from the template: instances x 730 hours, disk tier, provisioned RU/s |
| `usage` | Quantity from the assumptions file; no monthly cost until one is given |
| `free` | No charge of its own (VNets, NSGs, identities, logical SQL servers, ...) |
| `not priced` | No rule for the type, or no price matched; `Note` says which |
| `ambiguous` | Several prices matched; `Note` lists them and none is chosen |

`references/coverage.md` lists the priced resource types, how each is priced, and what each
leaves out.

## 3. Ask for usage, once

When `MissingAssumptions` is not empty, ask one question that lists each entry: resource, what
the quantity means (`Description`), and the `Suggested` value. Offer to use all the suggested
values. Write the answers to a temporary JSON file keyed by resource name, then quantity name:

```json
{ "law-prod": { "ingestionGB": 20 }, "stprod": { "dataGB": 250 } }
```

Run step 2 again with `-AssumptionsFile`. Do not invent a quantity the user did not give or
accept.

## 4. Report

- A table: resource, meter, quantity and unit, unit price, monthly cost, basis.
- The total and the currency, labelled "retail list price, not a bill".
- The region priced, and each assumption used, with its value.
- Every `not priced` and `ambiguous` line, with its note, so the total is visibly incomplete
  when it is.
- The notes that change the number: free grants not deducted, usage-based parts left out,
  upper bounds (serverless at full use, autoscale at its maximum).

Then delete the temporary `.bicepparam`, its snapshot and the assumptions file.

## Before and after a change

Use this when the question is what a change does to the cost, for example for a pull request's
description or `prove-it`'s evidence.

1. Pick the base: the merge-base with the default branch (`git merge-base origin/main HEAD`),
   unless the user names another ref.
2. Check the base out next to the repo, without touching the current checkout:
   `git worktree add --detach <temp-folder> <base>`.
3. Run step 1 in the base worktree and in the current checkout, with the same parameter values
   and `--location`. When the template does not exist at the base (a new template), write
   `{ "predictedResources": [] }` to a temporary file and use it as the base snapshot.
4. Compare, with one assumptions file for both sides (step 3 above covers asking for it):

   ```powershell
   pwsh -NoProfile -Command "& '<skill>/scripts/Compare-BicepCost.ps1' -BaseSnapshotFile '<base snapshot>' -HeadSnapshotFile '<head snapshot>' -AssumptionsFile '<assumptions>' | ConvertTo-Json -Depth 6"
   ```

   The result has `Changes` (each meter `added`, `removed`, `changed`, `unchanged` or
   `unknown`, with
   `Before`, `After` and `Change`), `BaseTotal`, `HeadTotal`, `Change`, `Complete` and
   `MissingAssumptions`.
5. Report the rows that are not `unchanged`, then the totals before and after and the monthly
   change, with the same labels and caveats as step 4 above. A side that is not complete makes
   the change incomplete too; say so.
6. Clean up: the temporary files, then `git worktree remove <temp-folder>`.
