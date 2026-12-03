# Software factory: principles, gates and findings routing

## Status

Accepted (2026-12-03). Design and phased plan: [`docs/design/software-factory.md`](../design/software-factory.md).
No skill has changed yet; each phase of the plan lands as its own change.

## Context

The agent pipeline in `ai-agents/skills/` (to-spec, to-tickets, implement-spec, code-review,
refine-until-ready, prove-it, to-pullrequest) is to become a "software factory": spec, then a
builder, reviewer and verifier loop, then a human merge. The research behind the design is in
the design doc. It covers Anthropic's harness and multi-agent posts, Cognition, pstack, gstack,
Google eng-practices and other companies' review practice. Its common conclusion is that many
agents may read in parallel but one agent writes. It also finds that decomposing a spec to fit
a context window no longer helps, and that extra checking only pays off at the edge of what the
model does reliably.

## Decision

1. **Verifiable objective.** Every spec states its objective as an outcome. It carries a
   verification surface for each acceptance criterion (command or scenario, plus a pass
   condition) and a baseline captured before the change. Done means every check passes, with
   evidence attached.
2. **Code-health gate.** A change that meets its objective and leaves health at or above the
   baseline is approvable. Net improvement in the touched code is the aspiration and never
   blocks. Following Google's standard of code review, nothing that definitely worsens health
   merges. Complexity the change introduces is cleaned before merge. Problems it only exposes
   become follow-up issues.
3. **Scope.** Every changed line traces to the objective. Cleanups are limited to lines already
   being changed. A preparatory refactor is its own stacked change, and only when it shrinks
   or simplifies the behaviour change.
4. **Small, self-contained changes** (Google "Small CLs"): one thing per change, with its tests,
   build green. Slices are cut for review and rollback, not for context-window size. One
   builder runs the whole stack for a spec.
5. **Findings go back to the same builder.** Review and verify findings return to the builder
   that wrote the change, which keeps its context. A fresh fixer is the fallback only when that
   context is lost or the builder returns "needs redesign". Review is capped at 3 rounds and
   verify at 2.
6. **Human gates.** Spec approval and merge are the scheduled gates. Event-driven gates: a stop
   rail firing, an irreversible action during a run, and optionally a change plan of more than
   about 3 PRs.
7. **Budget.** Per spec, as a multiple of a single-agent run on the same task: T0 at most 2x,
   T1 at most 5x, T2 at most 15x plus human review. Both runtimes are on subscription plans, so
   usage is read from the plan allowance. The Phase 0 eval is capped at 25% of either plan's
   weekly allowance.
8. **Scope of use.** The factory serves every repo the owner writes code in, across Claude Code,
   Codex CLI and Pi, on GitHub and Azure DevOps. Its core is instructions only. Hooks and
   scripts are few, self-contained and fail open, so they can be recreated on locked-down
   machines. The first pilot is this repo only.
9. **pstack.** Borrow five ideas into the existing skills; don't install the plugin. The ideas:
   findings carry a repro command; a failing repro lands before its fix; a verdict is bound to
   the code by patch-id; a per-repo verification map; autonomy set by reversibility.

## Rejected alternatives

- **A/B-testing same-builder against fresh-fixer routing before switching.** Rejected in favour
  of adopting same-builder now. The Phase 0 baseline acts as the regression check, and the
  routing reverts if acceptance pass rate or cost regresses.
- **Fresh implementer per ticket in parallel worktrees** (current `implement-spec`). Rejected:
  it means parallel writers on one spec, and it decomposes for context rather than review.
- **Google's literal bar, "definitely improves" health, as the blocking gate.** Rejected:
  neutral-health changes that deliver their objective are approvable.
- **Long-lived lead agents, build swarms and persona roles.** Deferred. Current models stall
  on peer coordination. They are revisited on each model release.
- **No human gate at merge** (StrongDM-style). Rejected: it depends on holdout scenarios and
  service twins this setup lacks.
