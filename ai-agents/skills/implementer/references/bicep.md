# Azure Bicep implementer rules

## Bicep design conventions

- **Parameters**: strongly type every param; add `@allowed`/`@minLength`-style constraints
  where the platform enforces them anyway; `@description` on every param and output.
  **`@secure()` on every secret-shaped param**, and never a default value on a secure
  param, never a secret literal in a `.bicepparam`/parameters file. Wire secrets from Key
  Vault references at deploy time.
- **Modules over copy-paste**: factor repeated resource shapes into local modules; keep
  module interfaces minimal (don't pass whole config objects where two scalars do).
- **Naming/location**: follow the repo's existing naming convention and `location`
  parameterisation; inspect sibling files first; don't invent a new scheme.
- **No `any()` escapes** unless the type system genuinely cannot express the shape; if you
  need one, comment the constraint that forces it.
- **API versions**: when touching a resource, keep its existing apiVersion unless the
  change needs a newer one; don't drive-by-upgrade versions across a file.

## Surgical changes in templates

Snapshot diffs make drive-by changes loud: an unexplained
hunk in the snapshot compare means you changed more than asked.

## Verification

Before reporting done, run the full gate from the `tdd` Bicep reference and show each command
and result: `bicep build`, `bicep lint`, PSRule for Azure, the snapshot compare (regenerate
and commit the snapshot **together** with the Bicep change when the diff is intended), and
the Pester golden-fixture suite.

Return report lines, in place of the shared RED→GREEN line:

- **RED→GREEN evidence**: per behaviour: which gate failed first (build/lint/PSRule/
  snapshot/Pester), the RED reason, the GREEN result.
- **Snapshot delta**: intended resource-level changes the snapshot compare showed, one
  line each (or "none").
