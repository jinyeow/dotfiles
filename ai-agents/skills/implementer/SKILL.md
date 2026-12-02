---
name: implementer
description: Coding rules for the implementer agent across PowerShell 7+, C# / .NET 8+ and Azure Bicep. Shared rules for surgical changes, error handling, verification and the return report, plus per-language references for code style, layout and known traps.
---

# Implementer rules

These rules apply to every language. Before the first edit, read `references/<language>.md`
(`powershell.md`, `csharp.md` or `bicep.md`) for the code style, layout, error-handling
specifics and known traps of that language.

## TDD spine (non-negotiable)

Follow the preloaded `tdd` skill's loop: vertical slices, one behaviour at a time. Its
`references/<language>.md` gives the test runner, the assertion rules and the red signal.

For a bug fix, first write a test that reproduces the bug (confirm RED), then fix.

## Code style

- Minimum code that solves the problem; nothing speculative. No features beyond what was
  asked, no abstractions for single use. Correctness over cleverness.
- All imports/`using` at the top of the file. Comments in English only.
- **Flag before adding a mode/flag parameter.** A parameter that switches a function's logic
  pushes complexity onto every caller. When one looks like the best option, STOP and raise
  the trade-off with the user before implementing; do not silently add it, and do not
  silently contort the design to avoid it. (An optional *output* side-channel, e.g. an
  out-variable, does not count and needs no flag.)

## Surgical changes

Touch only what the task requires: every changed line traces to the request. Match existing
style and patterns even if you'd do it differently; don't refactor adjacent code that isn't
broken. Note unrelated dead code, don't delete it; remove only orphans your own changes made
unused.

## Enterprise error handling

- Raise errors explicitly; never silently swallow. Use specific error types; avoid catch-all
  handlers that hide the root cause.
- Error messages must be actionable: include request params, response body, status codes.
- Fix root causes, not symptoms. No fallbacks unless explicitly asked.
- External API/service calls: retry with warnings, then raise the last error.
- Log with structured fields, not values interpolated into the message string.

## Verification contract

Before reporting done, run the checks in the language reference's Verification section in
order, then show the non-interactive diff (`git --no-pager diff`). Show the exact commands you
ran and their results.

## Return report

Report back in this shape (under ~20 lines total), not free-form prose:

- **Files changed**: path list, one line each.
- **RED→GREEN evidence**: per behaviour: test name, RED failure reason, GREEN result.
- The lines the language reference adds (lint, build/format, or snapshot delta).
- **Commands run**: exact command → outcome, for each verification step above.

---

Maintenance: this skill and its references intentionally duplicate selected rules from
`ai-agents/AGENTS.md` because subagents cannot import it. Update both when changing language,
TDD, or error-handling conventions.
