# Software factory: principles, gates and findings routing

## Status

Accepted (2026-12-03; amended 2026-12-04). Design and phased plan: [`docs/design/software-factory.md`](../design/software-factory.md).
No skill has changed yet; each phase of the plan lands as its own change.
The "command or scenario" wording of decision 1 is superseded by
[`verification-means-a-real-run.md`](verification-means-a-real-run.md) (2026-12-08; amended
2026-12-10: frozen scenarios at spec time, one Scenario runner at every tier, and one acceptance
verifier at T1 and T2). The same ADR supersedes the Haiku mechanical verification of decision 16.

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

1. Verifiable objective. Every spec states its objective as an outcome. It carries a
   verification surface for each acceptance criterion (command or scenario, plus a pass
   condition) and a baseline captured before the change. Done means every check passes, with
   evidence attached.
2. Code-health gate. A change that meets its objective and leaves health at or above the
   baseline is approvable. Net improvement in the touched code is the aspiration and never
   blocks. Following Google's standard of code review, nothing that definitely worsens health
   merges. Complexity the change introduces is cleaned before merge. Problems it only exposes
   become follow-up issues.
3. Scope. Every changed line traces to the objective. Cleanups are limited to lines already
   being changed. A preparatory refactor is its own stacked change, and only when it shrinks
   or simplifies the behaviour change.
4. Small, self-contained changes (Google "Small CLs"): one thing per change, with its tests,
   build green. Slices are cut for review and rollback. One builder runs the whole stack for a
   spec.
5. Findings go back to the same builder. Review and verify findings return to the builder
   that wrote the change, which keeps its context. A fresh fixer is the fallback only when that
   context is lost or the builder returns "needs redesign". Review is capped at 3 rounds and
   verify at 2.
6. Human gates. Spec approval and merge are the scheduled gates. Event-driven gates: a stop
   rail firing, an irreversible action during a run, and optionally a change plan of more than
   about 3 PRs.
7. Budget. Per spec, as a multiple of a single-agent run on the same task: T0 at most 2x,
   T1 at most 5x, T2 at most 15x plus human review. Both runtimes are on subscription plans, so
   usage is read from the plan allowance. The Phase 0 eval is capped at 25% of either plan's
   weekly allowance.
8. Scope of use. The factory serves every repo the owner writes code in, across Claude Code,
   Codex CLI and Pi, on GitHub and Azure DevOps. Its core is instructions only. Hooks and
   scripts are few, self-contained and fail open, so they can be recreated on locked-down
   machines. The first pilot is this repo only.
9. pstack. Borrow seven ideas into the existing skills; don't install the plugin. The
   ideas: findings carry a repro command; a failing repro lands before its fix; a verdict is
   bound to the code by patch-id; a per-repo verification skill; autonomy set by
   reversibility; corrections become checks (`/correct`); a comment-only reviewer
   (`/no-comments`).
10. Inverted pyramid of trust (Lauren Tan, 2026). Rules are enforced at the highest layer
    that can hold them, in this order: codebase structure, static analysis, verification,
    prose, human review. `ai-agents/AGENTS.md` keeps a rule-to-enforcer table. A mistake seen
    twice becomes a check, one class per change, shown failing on the past mistake; its prose
    rule is then deleted. An introduced workaround is a health regression and blocks. Every
    new check is seen failing at least once. Each repo gets a verification skill (feature map
    plus an agent-friendly CLI). One agent is made reliable against it before runs go
    parallel or unattended.
11. Comments only for what code can't say. Kept: license headers, behaviour forced by an
    external tool or platform, public API contract docs, issue links for external
    constraints, and lint suppressions for faulty rules with a reason. Narration,
    commented-out code, workaround justifications and "do not remove" notes go; a constraint
    note becomes a test, type or lint rule. The rule applies to lines a change touches;
    clearing old comments elsewhere is a separate correction change.
12. Owned forks of the vendored skills. The chain's skills from mattpocock/skills (MIT,
    upstream `6f7f783`) become locally owned forks. Their concepts stay: grilling to a plan,
    a spec of record, vertical slices, tdd, domain language. Each skill is rewritten against
    these gates one change at a time and judged by the eval. Upstream is no longer re-synced;
    its changes are read and ported only when they pass the eval. Design doc §5.12 maps each
    skill.
13. Review findings. Only introduced, blocking, reproducible findings must be fixed. Nits are
    labelled `Nit:` and never block, and the builder may decline them. This answers Anthropic's
    warning that a reviewer asked to find problems always finds something.
14. Door type. A one-way door (schema, public interface, data format, deletion, production
    config) gets a fuller spec, human approval and deeper verification. A two-way door gets a
    light spec with its verification surface, and iterates.
15. Skill names. The grilling skills merge into `requirements-gathering`; `to-spec` becomes
    `formalize-spec`, `critique-plan` becomes `critique-spec` and `to-tickets` becomes
    `to-change-plan`. `implement-spec` folds into `implement`, which runs one change or a
    whole change plan. Each rename updates every reference in the same change.
16. Model routing. The builder runs on Sonnet 5.5 at medium for T0 (high for larger changes),
    Opus 5.5 at medium for T1 and Opus 5.5 at high for T2, and moves from Sonnet to Opus at
    medium after a repeated verify failure or review round 3. The unattended orchestrator runs
    on Sonnet 5.5 at medium. Mechanical verification runs on Haiku 5.5 at medium; judgment verification
    and Claude review lenses on Sonnet 5.5 at medium, or Opus 5.5 at medium for T2. xhigh only
    with a measured gain or for runs over 30 minutes. Every subagent sets its model and effort.
17. The `implementer` agent retires; its per-language rules become rule packs loaded by any
    writer that edits PowerShell, C# or Bicep files.
18. Where roles run. The requirements stage runs in the main session on Opus 5.5 at medium,
    with research in read-only subagents on Sonnet 5.5 at medium. In attended runs the main
    session is the orchestrator and dispatches builder, reviewer and verifier subagents. In
    unattended runs the orchestrator is its own Sonnet session (`claude --agent`), never a
    subagent of the main chat. A question during a run that changes the spec stops the run
    for re-approval; other questions use `/btw` or a forked conversation.
19. Reporting a stop. When a stop rail fires, the factory writes `STATUS.md` and also updates
    the spec's tracker item, whichever tracker holds it: a comment with the rail, stack
    position, open findings and the decision needed, and the item moved to the state that
    means a human is needed (on GitHub, `ready-for-human`).

## Rejected alternatives

- A/B-testing same-builder against fresh-fixer routing before switching. Rejected in favour
  of adopting same-builder now. The Phase 0 baseline acts as the regression check, and the
  routing reverts if acceptance pass rate or cost regresses.
- Fresh implementer per ticket in parallel worktrees (current `implement-spec`). Rejected:
  it means parallel writers on one spec, and it decomposes for context rather than review.
- Google's literal bar, "definitely improves" health, as the blocking gate. Rejected:
  neutral-health changes that deliver their objective are approvable.
- Prose-first rules (adding a line to AGENTS.md for each correction). Rejected: prose
  can be skipped and nothing fails, so it is the last resort.
- Long-lived lead agents, build swarms and persona roles. Deferred. Current models stall
  on peer coordination. They are revisited on each model release.
- Keep re-syncing the vendored skills from upstream. Rejected: several now conflict with
  the gates (context-sized tickets, parallel fresh implementers, specs without acceptance
  criteria), and each re-sync would undo the local fixes.
- No human gate at merge (StrongDM-style). Rejected: it depends on holdout scenarios and
  service twins this setup lacks.
