# Software Factory: design and plan

Date: 2026-12-03 · Status: accepted design; Phases 0a to 7 implemented. Decisions: [ADR](../adr/software-factory-principles-and-gates.md).

---

## 0. TL;DR

1. The ladder is real, but only its lower rungs pay off today. Adopt these rungs:
   - one goal plus a verification surface
   - read-only fan-out
   - effort scaling
   - builder, reviewer and verifier working as a pair
   - one manager thread

   Defer long-lived leads and build swarms. Use a swarm only for read-only bug-bash and security sweeps.
2. Core rule: many readers, one writer. Anthropic, Cognition and the Claude Code subagent guidance all reach this conclusion independently.
   - Parallelise reading: research, review lenses, verification scenarios, bug hunting.
   - Keep writing to one builder per spec.
3. Decompose for review and rollback. Small CLs, stacked, exist so each change is easy to review and revert. Fitting under ~150k tokens is no longer a reason to split work. The current `to-tickets` and `implement-spec` decompose for context, with a fresh implementer per ticket. That is the pattern the recap and Anthropic's harness post say to retire.
4. The principles fit Google's standard almost exactly. They are written down as five checkable gates:
   - Verifiable objective
   - Health floor
   - Scope trace
   - Small self-contained change
   - Comments only for what code can't say

   Every other source reviewed agrees. Section 4 lists five tensions and how each is resolved.
5. Borrow from pstack; don't install it. It overlaps heavily with what this repo already has, and it is Cursor-first and heavy on tokens. Seven ideas are worth taking; see section 3.
6. Measure before restructuring. Build a small replay eval first, using past issues and PRs from this repo, so each harness change is judged on evidence. That applies the "verifiable" principle to the factory itself.
7. Enforce rules at the highest layer that can hold them. Lauren Tan's inverted pyramid of trust puts architecture and static checks first, then verification, then prose, with human review last (§4.3). Every correction becomes a deterministic check where it can, and prose rules shrink over time.

---

## 1. Synthesis of "What Comes After Loops", corrected against primary sources

| Rung | Recap's claim | What the primary sources say | Use it? |
|---|---|---|---|
| 1. One agent + goal + self-check | Give the outcome and let the agent choose the steps. Models now keep going on their own, so `/go` and Ralph loops are obsolete. | Codex `/goal` exists: "keep working … toward a verifiable stopping condition", written as outcome, verification surface and constraints. Claude Code best practices say "looks done is all it has to go on" without something to run. No `/go` command could be verified. | Yes. This is the foundation. |
| 2. Fan-out | Only for truly independent work, such as research or bug hunting. Spec→ticket→subagent decomposition is now harmful. | Anthropic: multi-agent fits poorly with "most coding tasks", and "two subagents editing the same file … recipe for conflict". Cognition (Apr 2026): "agents contribute intelligence while writes stay single-threaded." | Yes, for reads only. |
| 3. Effort scaling | Send hard sub-problems to a stronger model and cheap work to a cheaper one. | Anthropic advisor tool (Apr 2026): the executor consults an Opus advisor at hard decisions, at +2.7 SWE-bench and −11.9% cost. Anthropic's research system already had effort-scaling rules. | Yes. The repo's routing already does this; the advisor pattern is missing. |
| 4. Pairs (builder ↔ QA) | Builder → reviewer → verifier, with findings sent back to the *same* builder (claimed 38% cheaper). At most 3 review rounds and 2 verify rounds. | Anthropic harness post (Mar 2026): planner/generator/evaluator, GAN-inspired, 3 QA rounds, sprint construct removed. "Every component in a harness encodes an assumption about what the model can't do." Evaluator lift exists only at the edge of capability. | Yes, with verification depth set by risk. Decided: adopted now (2026-12-03). The claim rests on n≈10, so Phase 0 metrics act as the regression check. |
| 5. Manager thread | One "chief of staff" thread delegates to the other threads. | Codex subagents and threads exist. "Manager thread" could not be verified as an official term. | Yes, as a thin orchestrator plus a shared worklog. |
| 6. Long-lived leads | Not reliable yet. Agents build bureaucracy and stall. | Anthropic (Aug 2026): agents "stumble" as long-lived peers without hierarchy. Failure modes include conformity, queue flooding, turf wars and collusion. "Coordination doesn't naturally emerge from stronger intelligence." | No. Revisit with each model release. |
| 7. Swarms | Work for independent tasks like vulnerability hunting (21→266 finds), and fail for tangled build work. | True, but tokens per vulnerability were comparable within the core directories; the swarm mostly found more by covering more ground. The Navier-Stokes run was a flat messaging swarm producing a disputed disproof. The Minecraft run was n=1. | Only for read-only bug-bash and security sweeps, and optional. |

Factual corrections to the recap:
- The talk premiered at DevDay San Francisco on 2026-09-29 (Pathak & Provencher). The Tokyo edition was on 2026-10-20.
- The exact ladder could not be confirmed against a transcript.
- In the Anthropic post, the sprint construct was removed in V2 of the harness.

The lesson that survives every source: a harness should get *simpler* as models improve. Each component should record which assumption it encodes, so it can be tested again and delete it when the assumption stops holding (see §6.8).

---

## 2. The current setup, mapped to the ladder

The repo already has most of a factory. The chain is:

`grill-with-docs → [council] → to-spec → [to-hld] → to-tickets → critique-plan → implement / implement-spec → code-review → prove-it → refine-until-ready → [cross-examine] → to-pullrequest → wrapup / retro`

It already runs on three runtimes, and the pieces map to the ladder as follows:
- Fan-out: the `code-review` lenses, each with an independent validator.
- Cross-model review: the Codex MCP second opinion.
- Rails: `refine-until-ready` caps on cycles, scope breach, size budget, oscillation and no-progress.
- Proof levels: `prove-it`, from 1 (asserted) to 5 (reproduced).
- Worklog: project-brain `STATUS.md`.
- Guardrails: destructive-git and AI-reference guards.

Here is where it diverges from the target:

| # | Gap | Evidence | Why it matters |
|---|---|---|---|
| G1 | The spec template has no acceptance criteria or verification section | The `to-spec` template has only Problem, Solution, User Stories, Decisions, Testing, Out of Scope. Yet `AGENTS.md:127` *requires* "acceptance criteria with how each one is verified". | It breaks principle (a) at the source. |
| G2 | Work is decomposed for the context window | `to-tickets:33` says "sized to fit in a single fresh context window". `implement-spec` uses a fresh implementer per ticket, in parallel worktrees, with a merger agent. | This is the pattern the recap and Anthropic retired, and it means parallel writers. |
| G3 | Two inconsistent fix paths, both fresh-agent | `implement-spec` makes one fresh-implementer pass with no loop. `fix-findings` uses fresh fixers per unit. | It contradicts the adopted same-builder routing. `implement-spec` also skips prove-it. |
| G4 | No explicit code-health floor or bar | The rubric blocks on severity, spec and convention, but has no "health ≥ baseline" gate and no "introduced vs exposed" rule. | Principles (b) and (c) aren't enforced. |
| G5 | Verification depth isn't tied to risk | prove-it runs everywhere or nowhere. | Wasted effort inside the model's capability, and too little at its edge. |
| G6 | Human gates block AFK runs | `tdd` says "No test … at an unconfirmed seam". `to-spec` and `to-tickets` also wait for approval. | The factory can't run unattended between the spec gate and the PR gate. |
| G7 | No advisor or escalation pattern | Nothing in the repo implements one. | Missing effort-scaling rung. |
| G8 | Drift | ADRs name skills that no longer exist. GLOSSARY has stale "fleet launcher" terms. `implement` lost its worktree step. `ask-matt`, `router` and `review` overlap. `implement-spec` names no model, against `AGENTS.md:38`. | Agents read stale instructions. |
| G9 | Codex and Pi review loops unproven | The findings-store write path on Codex has gaps. The Pi path was never run live. | Cross-model review is the strongest lever and is the shakiest part. |

---

## 3. pstack: what it is and what to borrow

Most likely meaning: Lauren Tan's ("poteto") pstack, at `cursor/plugins/pstack`. It is MIT-licensed, v0.15.50 as of 2026-12-02, and installs in Claude Code with `/plugin marketplace add cursor/plugins`. Its tagline is "go fast, go deep first… write less, but higher quality code."
- Size: 59 skills, including 24 one-line principles. A `/poteto-mode` router copies a playbook's steps into a todo list.
- Planning: "the best spec is code." Tan plans by writing code. The agent restates the problem in its own words; a README or tutorial is written first; design forks are settled by prototypes behind a switcher, or by `/architect`, which has several models sketch an interface (caller usage, types, signatures), a model from another family judge, and the builder scrap the sketch when it needs workarounds or type escapes. A tactical multi-phase plan follows only once the design is settled, and is deleted after. Abstract plans are not reviewed adversarially, because models "hallucinate theoretical risks" about them.
- Review: multi-model adversarial `/interrogate`. A finding survives only if a rerun command proves it.
- Merging: stacked PRs land bottom-up. A verdict must come from an agent that did not write the code, and `git patch-id` checks that a verdict still covers the code after a rebase.
- Parallelism: `/swarm` and `/arena`.
- Models: per-role model file.

(Not to be confused with `no-session/pstack`, a small gstack fork for solo founders.)

Borrow:
1. Findings must carry a repro command. A review finding without a command that demonstrates it is advisory only. This cuts the "reviewer always finds something" churn that Anthropic warns about, and it fits the verifiability principle.
2. Failing repro lands before the fix, as a separate commit, for bug fixes.
3. The verdict is bound to the code by patch-id. Evidence goes stale automatically when code changes after review or verification.
4. Project-local verification skill (`/create-verification-skill`). Each repo gets a generated "how to verify things here" map: commands, surfaces and fixtures. The builder and verifier both read it instead of rediscovering it.
5. Reversibility-based autonomy. "Just do it" for reversible actions, pause for irreversible ones. This is the same as Amazon's one-way and two-way doors.
6. Corrections become checks (`/correct`). A mistake seen twice is a class, fixed at the highest layer that can hold it, one class per change (§4.3).
7. A comment-only reviewer (`/no-comments` and its Comment Sicko agent). It deletes narration and workaround justifications and offers to turn constraint notes into tests, types or lint rules (gate K).

Proposed from Pt. 2 (pending decision):
8. `requirements-gathering` opens with the agent restating the problem in its own words.
9. A design fork the interview can't settle is settled in code before `formalize-spec`: throwaway prototypes, or for an interface, sketches from two model families judged by a third. Sketches are inputs to the spec and are thrown away, so this is not parallel writing on the change itself.
10. A shared API or user-facing tool gets its README or tutorial written first, as part of the spec.
11. `critique-spec` checks only against concrete artifacts: the contract fields, the domain model, ADRs and the code. It never asks a model to imagine risks in the abstract.

Don't borrow:
- Code in place of a written contract. Gate V needs the verification surface before code. The contract says what must be true and how it is checked. It leaves the way to build it to the builder, and that is the part of planning pstack objects to.
- Arena and swarm for writes. It is the parallel-writer pattern again, and expensive.
- Cursor-only automation.

For comparison, gstack is role- and product-led with heavy upfront planning. Its useful idea is deleting skills that lose to a plain prompt in evals, which belongs in Phase 9.

---

## 4. Principles: synthesis and tensions

### 4.1 The principles as gates

| Gate | Rule | Source alignment | How an agent checks it |
|---|---|---|---|
| V: Verifiable objective | The spec states the objective as an outcome, plus a *verification surface*: commands, scenarios and pass conditions, with a baseline captured *before* the change. "Done" means every check passes, with evidence attached. | Codex `/goal`; Claude Code best practices; Meta and Phabricator test plans; Anthropic evaluator; pstack prove-it-works | Spec lint (`critique-spec`); prove-it evidence bound to the commit |
| H: Health floor | No change introduces a degradation in health. Complexity the change *introduces* is cleaned now. Problems it merely *exposes* get a follow-up issue. | Google "Standard" and "Pushback"; Microsoft CSE | A reviewer lens with a baseline-vs-branch comparison: lint, analyzer and test counts, complexity deltas |
| S: Scope trace | Every changed line traces to the objective. No drive-by refactors, no speculative generality. | Google "over-engineering"; GitLab MVC; `ai-agents/AGENTS.md` "surgical changes" | A scope lens. `refine-until-ready` already has scope-breach and size-budget rails. |
| C: Small, self-contained change | Each change does one thing, includes its tests, leaves the build green, and ships any new API together with its usage. Size is about concept and spread; ~100 lines is the default and above ~400 needs a reason. Structural tidying goes in its own commit or CL, stacked ahead of the behaviour change. | Google "Small CLs"; Beck *Tidy First?*; Shopify; DORA small batches, which matter *more* with AI | Diff-size and spread check; "structure vs behaviour" commit check |
| K: Comments only for what code can't say | Allowed: license headers; behaviour forced by an external tool, platform or vendor; public API contract docs (for example PowerShell comment-based help on exported functions); a link to an issue that records an external constraint; a lint suppression for a faulty rule, with its reason. Everything else goes: narration, commented-out code, workaround justifications, "do not remove" or "IMPORTANT" notes. A constraint note becomes a test, type or lint rule. A clearer name or structure beats a comment. Applies to lines the change touches; removing old comments elsewhere is its own correction change. | Lauren Tan (comments give agents a place to excuse workarounds, go stale, and can't be enforced; her team removed about 98% of them); pstack `/no-comments`; Google style guides keep comments for intent the code can't show | A comment lens: a fresh read-only reviewer over added comment lines. Later, a diff check on added comment lines per language |

### 4.2 Tensions and conflicts with these principles

| # | Tension | Recommended resolution |
|---|---|---|
| T1 | Google's bar is "definitely improves" health; ours is "keeps it the same or improves." Google's is stricter on paper, so a neutral-health change passes ours and not Google's literal wording. | Use two levels. The *gate* (blocking) is health ≥ baseline and the objective met. The *aspiration* (non-blocking) is net improvement in the touched code. In Google's usage, "improves" already counts the delivered functionality, so in practice the two readings agree. Decided. |
| T2 | Boy Scout Rule says leave the campground cleaner, which pulls against "never expand scope." | Clean only inside the lines already being changed; Google allows "small cleanups such as fixing a local variable name". Everything adjacent becomes a follow-up issue (Microsoft: "don't block the current PR due to issues that are out of scope"). Decided. |
| T3 | Preparatory refactoring ("make the change easy, then make the easy change"; Beck, Fowler, Google) can look like scope expansion. | Minimality is measured per change, and an objective may take several changes. A behaviour-preserving prep change is in scope only if it shrinks or simplifies the behaviour change. It must be stacked separately, pinned by tests, and must name the change it enables, so Beck's "pointless tidying" criticism doesn't apply. Decided. |
| T4 | "Clean it up later" is how health erodes. | Follow Google's rule: complexity *introduced* by this change must be cleaned before merge, and "later" isn't allowed. Pre-existing problems get a ticket, with no TODO-and-forget. Decided. |
| T5 | Verification overhead vs small changes, and design-doc culture vs iteration | Use Amazon's door test. For one-way doors (schemas, public interfaces, data formats, deletion, production config), write a heavier spec, have a human approve it, and verify more deeply. For two-way doors, use a light spec plus its verification surface, and iterate. The overhead per change stays fixed because the test plan is part of the change, as in Meta's model. Decided. |

One more conflict, with the AI-review literature. Anthropic warns: "A reviewer that's asked to find problems will always find something. If you fix every finding, you end up with extra abstraction layers." So review findings themselves are a scope-creep vector. The rule should be: only *introduced, blocking, reproducible* findings must be fixed; nits are labelled and never block, as in Google's "Nit:" convention. Decided (2026-12-04).

The research found no source that contradicts these core principles. Meta's "move fast" was softened years ago ("move fast with stable infrastructure"), and Google SRE's error budget shows how speed and the health gate coexist.

---

### 4.3 The inverted pyramid of trust

Source: Lauren Tan (poteto), "All Code Is Slop (Except Mine)", AI Engineer Code Summit, 2026-11-14, as summarised in the 70ki8suda write-up; her "Complete Guide to pstack Pt. 1" (X, 2026-08-31); and pstack's `/correct`, `/no-comments` and `/create-verification-skill` skills.

Invest from the top down. The higher the layer, the wider it is and the earlier it gets attention:

| Layer | Holds | Needs judgment? |
|---|---|---|
| 1. Codebase | API design, architecture, directory boundaries, one way to do each thing | No: wrong code doesn't fit |
| 2. Static analysis | Lint, types, analyzers, tests | No: violations fail mechanically |
| 3. Verification | Runtime and formal verification, captured evidence | Finds bugs and proves properties |
| 4. Prose | AGENTS.md, skills, rules | Only what needs judgment |
| 5. Human review | Whatever is left | Narrowest layer |

How this changes the factory:

1. Each gate and rule names its enforcer at the highest layer it can live at. `ai-agents/AGENTS.md` carries a rule-to-enforcer table. A rule backed only by prose is a candidate for encoding.
2. Corrections become checks. A mistake seen twice is a class. The fix goes in at the highest layer that can hold it, one class per change, and the new check is shown failing on the real past mistake. When the mistake becomes impossible, its prose rule is deleted. This is the main way the setup gets simpler over time.
3. Workarounds count as health regressions. Agents copy the nearest example, so one band-aid spreads: in Tan's example, one `setTimeout` fix became 183 timers in five weeks. An introduced workaround blocks under gate H. The builder fixes the root cause, or lands the smallest in-scope fix and files the root cause as an issue, without a justifying comment.
4. Comments follow gate K.
5. A check never seen failing proves nothing. Every new acceptance check, test and lint rule is shown failing on the base commit or on a seeded mistake. `prove-it`'s base-vs-branch run already does this for acceptance criteria.
6. Verification is infrastructure. Each repo gets a verification skill: a feature map (each feature, how to reach it, what proves it works) and a small agent-friendly CLI (composable commands, `--dry-run` on destructive ones, errors that say what to do instead, full `--help`, JSON output). A maintenance pass keeps it current. Human review then inspects evidence instead of reading every line.
7. Fix the inner loop before automating. One agent must be reliable against a working verification skill before runs go parallel or unattended. The phase order in §6 follows this.

Tension with gate S: Tan's "gardener" keeps refactoring and adding lint rules, which can look like scope expansion. A correction is its own change, with its own objective ("make mistake class X impossible") and its own verification. It never rides along inside a feature change.

## 5. Target design

### 5.1 Shape

```
                ┌──────────────────────────────────────────────┐
  human ⇄ Orchestrator (manager thread, no write tools)          │
                │ reads/writes: GitHub issue (spec of record), │
                │ project-brain STATUS.md (worklog)            │
                └───────┬──────────────────────────────────────┘
                        │ one spec = one run
   ┌────────────────────▼─────────────────────────────┐
   │ S1 SPEC  (human gate: approve spec + verification)│
   └────────────────────┬─────────────────────────────┘
                        ▼
   ┌───────────────────────────────────────────────────┐
   │ S2 CHANGE PLAN: ordered stack of small changes    │  ← sized for
   │   (tidy → behaviour → cleanup), review-sized      │    review and rollback
   └────────────────────┬──────────────────────────────┘
                        ▼
   ┌───────────────── per change in the stack ─────────────────┐
   │ S3 BUILDER (one, long-lived for the whole spec; compacts) │
   │      ⇅ findings (≤3 rounds)                                │
   │ S4 REVIEWER pair: fresh, cross-model, parallel lenses      │  many readers
   │      ⇅ failures (≤2 rounds)                                │
   │ S5 VERIFIER: acceptance scenarios, fan-out per scenario,   │  one writer
   │    depth set by risk tier                                  │
   └────────────────────┬───────────────────────────────────────┘
                        ▼
   ┌───────────────────────────────────────────────────┐
   │ S6 DELIVER: stacked draft PRs + evidence          │
   │   (human gate: merge)                             │
   └────────────────────┬──────────────────────────────┘
                        ▼
   S7 LEARN: retro → harness assumption register → eval replay
```

### 5.2 Roles (keep it to four)

| Role | Writes? | Default model (to be evaluated) | Notes |
|---|---|---|---|
| Orchestrator | No | Attended: the main session, Opus 5.5 at medium. Unattended: Opus 5.5 at medium, as its own session (decided 2026-12-05: in eval runs 4 to 7 every Sonnet session that ran the review shortened `code-review`) | Holds the goal, the worklog and the stop rails. Dispatches and never edits. This is `chief-orchestrator`, slimmed. See "Where each role runs" below. |
| Builder | Yes, and the only writer | T0: Sonnet 5.5 at medium, high when the change spans several files or runs long. T1: Opus 5.5 at medium. T2: Opus 5.5 at high | One per spec. It keeps its context across review and verify rounds; review and verify findings come back to it (decided). A fresh fixer is used only when the builder's context is lost or it returns "needs redesign". A Sonnet builder that fails the same verify check twice, or reaches review round 3, hands the change to Opus 5.5 at medium. Can call an advisor (Fable 5.2) when stuck, with a `max_uses` cap. |
| Reviewer | No | Codex (gpt-5.6-sol) plus Claude lenses: Sonnet 5.5 or Opus 5.5 at medium, as `reviewer-models.md` picks, at every tier (decided 2026-12-05: in the Phase 9 ablation, T2 reviews that ran most lenses on Sonnet found every seeded bug the baseline found) | Fresh context and a different model from the builder (correlated blind spots are pstack's main critique). Applies the §4.1 rubric. Findings carry a repro command. |
| Verifier | Writes only test and evidence artifacts | Mechanical pass conditions: Haiku 5.5 at medium. Judgment scenarios: Sonnet 5.5 at medium for T1, Opus 5.5 at medium for T2 | Runs the spec's verification surface on base and branch (prove-it) and fans out per scenario. Skipped at T0 (§5.6). |

Why these models (decided 2026-12-04; the eval confirms or replaces each default). Usage is limited, so each role runs on the cheapest model and effort that the evidence supports:
- Builder. Anthropic positions Sonnet 5.5 for well-scoped everyday tasks and bug fixes, and Opus 5.5 for complex work that needs sustained judgment. Opus uses several times more of the plan allowance per turn. Opus 5.5 at medium matched or beat the previous Opus at high on multistep coding with about half the tokens. xhigh is reserved for runs over 30 minutes or a measured gain, and max is not used. Sonnet at xhigh would approach Opus token use for near-Opus quality, so a T0 change that outgrows Sonnet at high moves to Opus at medium instead. Cheap models can take 2 to 3 times the turns on multistep work, so the escalation rule catches a struggling Sonnet run early. Opus 5.5 widens scope on its own and verifies without being asked, so the builder prompt carries a scope instruction and no "double-check" lines.
- Orchestrator. Little reasoning: it routes, reads short reports and applies the rails. The rails are numeric (rounds, budget, stop conditions), so a stop decision needs no deep thought, and the rubric and the human gates carry the real judgment. Not Haiku: a missed stop is costly, and it must judge whether a report hides a failure. The eval overturned this for unattended runs: the orchestrator also runs the review loop, and every Sonnet session that did so shortened `code-review`, so it runs on Opus.
- Verifier. When a pass condition is mechanical (exit code, exact output, JSON field), the verifier only runs commands, compares results and captures evidence, which suits Haiku 5.5. Medium, because at low effort models more often stop early or skip checks. Gate V pushes pass conditions toward mechanical. A scenario that needs interpretation goes to Sonnet or Opus by tier. Phase 5 tests the Haiku verifier on seeded T1 failures: it must catch every one.
- Every subagent definition sets `model` and `effort`; an unset subagent inherits the session's model, which is Opus by default.
- Requirements stage. `requirements-gathering`, `formalize-spec` and `critique-spec` run in the main session on Opus 5.5 at medium (decided 2026-12-04): Anthropic recommends Opus for architecture decisions, and the spec bounds the quality of everything after it. Research during this stage goes to read-only subagents on Sonnet 5.5 at medium, or Haiku 5.5 for plain page reads, which return conclusions only. A hard question raises `/effort`, which keeps the prompt cache on the 5.5 models; `/model` does not, because each model has its own cache.

Where each role runs (Claude Code):
- Attended, with the human at the keyboard: the main Opus session is the orchestrator. After spec approval it dispatches the builder, reviewers and verifiers as subagents whose definitions set the model and effort for the tier, and resumes the same builder subagent with each round's findings. The builder reads the spec of record, not the chat. Orchestration turns are short, so running them on Opus costs little, and the human can interject at any point.
- Unattended: the orchestrator is a separate session started with `claude --agent <orchestrator>` (the agent's `model` applies to the main thread; effort comes from `CLAUDE_CODE_EFFORT_LEVEL`, since frontmatter effort is documented for subagents only), either in the background (`claude --bg`) or headless (`claude -p`) for scheduled runs. It dispatches the same subagents. Results land in the draft PR, its evidence and `STATUS.md`, and the human meets the run at the merge gate.
- Not a Sonnet orchestrator subagent under the Opus chat: its run would be invisible until it returned, the human could not interject, and each nesting level uses up Claude Code's three-level subagent depth limit.

#### Running unattended: a walkthrough

An unattended run is a second Claude Code session with no chat window. One command starts it after the spec gate, and it works through the approved spec on its own. Phase 7 builds and tests this; nothing below exists yet.

```
 ATTENDED (human at the keyboard)          UNATTENDED
 ───────────────────────────────           ─────────────────────────────────────────
 claude  (Opus, medium)                    claude  (Opus, medium)
   requirements → spec → human approves      requirements → spec → human approves
   │                                         │   spec of record on the tracker item
   │ same session carries on                 │
   ▼                                         ▼  one command starts the run
 Opus session = orchestrator               ┌──────────────────────────────────────┐
   ├─ builder subagent                     │ background session "spec-400"        │
   ├─ reviewer subagents                   │ claude --agent factory-orchestrator  │
   └─ verifier subagent                    │ Opus 5.5, medium; no chat window     │
   (human watches, can interrupt)          │  ├─ builder subagent  (model by tier)│
                                           │  ├─ reviewer subagents               │
                                           │  └─ verifier subagent                │
                                           └───────┬──────────────────────────────┘
                                                   │ writes to
                                                   ▼
                     branch, draft PR, evidence, STATUS.md, tracker item comments
                                                   │
                                   human returns   ▼
                               claude agents / logs / attach → merge gate
```

Scenario: issue #400, a T1 change.

1. Spec, attended, on Opus. In the main session:
   ```
   claude
   > /requirements-gathering      # interview; research goes to subagents
   > /formalize-spec              # writes the spec onto issue #400
   > /critique-spec               # spec lint
   ```
   The human approves the spec on the tracker (on GitHub, the `ready-for-agent` label). That is the spec gate, and the session can end.
2. Start the run, in the repo:
   ```
   CLAUDE_CODE_EFFORT_LEVEL=medium claude --bg --name spec-400 \
     --agent factory-orchestrator "Run the factory on issue #400"
   ```
   `--agent` makes the whole session that agent, whose definition sets `model: sonnet` and has no edit tools. `--bg` starts it as a background session and returns at once. The variable sets effort because frontmatter `effort` is documented for subagents only.
3. The run. The orchestrator reads #400 and sees T1, so the builder is Opus 5.5 at medium. The builder works the change plan slice by slice on a branch. Reviewer subagents (Codex, plus Claude lenses on Sonnet) return findings to the same builder, up to 3 rounds. The verifier runs the acceptance checks on base and branch (Haiku for mechanical checks, Sonnet for judgment) and saves the evidence. The orchestrator opens a draft PR with the evidence and keeps `STATUS.md` and the tracker item current. If a stop rail fires, it stops and reports as §5.8 says.
4. Checking in, optional:
   ```
   claude agents        # background sessions and their state
   claude logs <id>     # what the run has done so far
   claude attach <id>   # open it as a chat; the run becomes attended
   claude stop <id>     # end it
   ```
5. Merge gate. The human reads the draft PR and its evidence, then merges it or sends it back.

Limits:
- `--bg` runs on the local machine, so the run stops if the machine sleeps or shuts down. A run that must survive that goes to a cloud session instead. Phase 7 decides which.
- Phase 7 confirms that `--bg`, `--agent` and the effort variable combine in one command, and that the background session can run Codex for review.
- The `factory-orchestrator` agent is `chief-orchestrator`, slimmed (Phase 7). Today's version still dispatches the retired `implementer`.
- On a locked-down machine the background session is Claude Code itself, so it adds no script.

Explicitly no extra personas such as designer, ops, security lead or PM. The Minecraft run, the recap author's own persona trial and Anthropic's research all show persona proliferation turning into bureaucracy. Security and performance stay as reviewer lenses that switch on by trigger, as they do today.

### 5.3 Spec contract (S1)

This is the `formalize-spec` template (today's `to-spec`). It fixes G1:

```
## Objective           a measurable end state, e.g. "p95 < 200 ms"
## Non-goals           explicit out-of-scope list
## Door type           one-way | two-way  (+ why)
## Risk tier           T0 routine | T1 edge-of-capability | T2 one-way/irreversible
## Baseline            commands run on main + captured results (before the change)
## Acceptance criteria each AC: id · scenario · command/surface · pass condition
## Health floor        checks that must not regress (lint, analyzer, tests, perf budget)
## Change plan         ordered stack: [tidy] → [behaviour] → … ; each with its ACs
```

Spec lint (`critique-spec`) rejects a spec where any of the following hold:
- an acceptance criterion has no command or pass condition
- a one-way door has no human sign-off
- the baseline is missing

### 5.4 Change plan (S2): `to-change-plan`, replacing the to-tickets and implement-spec decomposition

- A slice is a reviewable, revertible, self-contained change. Context-window size plays no part in cutting it.
- The builder executes the stack sequentially and lets compaction handle context.
- Parallel worktrees only for genuinely disjoint specs, never for slices of the same spec.
- Each slice:
  - One thing. A tidy slice changes structure only; a behaviour slice changes behaviour only.
  - Ships its tests and its AC checks.
  - Leaves the build green.
  - Size: about 100 changed lines by default; over about 400, or over about 10 files, it needs a stated reason.

### 5.5 Review (S4): rubric changes

- Blocking: only *introduced* findings that are HIGH or MED severity, a spec miss, a health-floor regression, or a scope breach, and carry a repro command or exact evidence.
- Nits: labelled `Nit:` and never block. The builder may decline them.
- Exposed pre-existing problems: filed as follow-up issues (`needs-triage`), never fixed in this change.
- Verdict: follows the Google standard. "LGTM with comments" is allowed.
- Workarounds: an introduced workaround is a blocking health finding (§4.3).
- Comments: a comment lens applies gate K to added comment lines.
- Recurring findings: a finding class seen twice goes to the correction loop (§4.3), so the next run catches it with a check.
- Rounds: at most 3. Then escalate to the human with the open findings.

### 5.6 Verification (S5): depth by risk tier

| Tier | When | Verification |
|---|---|---|
| T0 | Routine, well inside model capability | Unit tests and lint from the spec. The builder self-verifies and the reviewer spot-checks the evidence. No separate verifier. |
| T1 | At the edge of capability: concurrency, sync, migrations, cross-runtime behaviour | A separate verifier runs prove-it base-vs-branch on every acceptance criterion. Proof level ≥ 4. |
| T2 | One-way doors, production config, security-sensitive | T1 plus a human review of the evidence before merge. |

This follows Anthropic's finding that an evaluator adds lift only at the edge of capability, and keeps cost proportional.

### 5.7 State and evidence

- Spec of record: the GitHub issue, labelled `ready-for-agent`.
- Worklog: project-brain `STATUS.md`, already auto-loaded. It records goal, stack position, round counts and blockers.
- Findings: the existing JSONL store.
- Evidence: one file per acceptance criterion, keyed by commit and patch-id (borrowed from pstack). Evidence is stale if the patch-id changes.
- PRs: stacked drafts. The PR body contains what and why, the test plan, an evidence table, and the follow-up issues that were filed.

### 5.8 Stop rails

- Keep the `refine-until-ready` rails.
- Add a token and time budget per spec, declared in the spec.
- Add a stall detector: no AC moved from fail to pass in N rounds.
- On any rail, stop and report in two places, then ping the human. Never widen scope to get unstuck.
  - `STATUS.md`: the rail that fired, stack position, round counts, open findings and what the human must decide.
  - The spec's tracker item (GitHub issue, Azure DevOps work item, Jira ticket, whichever holds the spec of record): a comment with the same summary and a link to the branch or draft PR, and the item moved to the state that means a human is needed. On GitHub that swaps `ready-for-agent` for `ready-for-human`. Each repo's `docs/agents/issue-tracker.md` maps this for its tracker.
- Questions during a run (decided 2026-12-04):
  - An answer that would change the objective, acceptance criteria, non-goals or scope is a spec change. The run stops at a rail, the spec is amended in the requirements stage and re-approved, and the builder resumes against the new spec. Nobody redirects the builder mid-run.
  - A question asked only to understand the work goes through `/btw`, which stays out of the session's context, or through `/branch` or `/fork`, which copy the conversation. The run is untouched.
  - Facts the builder needs to continue come from a read-only research subagent that it dispatches itself.

### 5.9 Portability: every repo the owner writes code in

- Runtimes: Claude Code, Codex CLI and Pi. The contract lives in portable skills and `ai-agents/AGENTS.md`. Runtime-specific parts stay thin adapters.
- Trackers and hosts: GitHub and Azure DevOps. `to-pullrequest` already handles both; the spec of record and evidence must too.
- Locked-down machines: no `git clone`; hooks and scripts run only when the script file is created on the machine itself.
  - The factory's core is instructions: skills and markdown.
  - Enforcement hooks and scripts stay few, small and self-contained, with no dependencies between script files, so recreating them on such a machine is cheap. They are listed in one manifest.
  - Hooks fail open, so a hook that hasn't been recreated yet leaves the rule standing as written guidance.
  - Out of scope for the pilot.
- Stacked PRs: they degrade to sequential PRs where the host or tooling can't stack.


### 5.10 Human gates

There are two scheduled gates, spec approval and merge, plus three that are event-driven. The research supports this split (see Q3).
- Rail escalation: when a stop rail fires, or review or verify runs out of rounds, the factory stops and asks.
- Spec change: a question during a run whose answer changes the spec sends the spec back for re-approval (§5.8).
- Irreversible action: pause before any one-way-door action during a run, such as a live data migration, deploy, production config change, deletion, or a push to a shared branch. T2 also adds a human review of the evidence before merge.
- Large multi-PR plans (optional): a quick look at the change plan before building, when the stack has more than about 3 PRs or crosses a one-way door. pstack waits for the operator's go at this point.

### 5.11 Budget

Both runtimes are on subscription plans, so the binding limit is the plans' usage allowance, read from each tool's plan-usage readout before and after a run. Budgets are multiples of a single-agent run on the same task, because that is what the research reports ratios against:

| Tier | Budget per spec | Basis |
|---|---|---|
| T0 routine | <= 2x single-agent | evaluator lift is small inside model capability |
| T1 edge of capability | <= 5x | multi-agent vs single-agent token ratio (~15x vs ~4x chat) |
| T2 irreversible | <= 15x, plus human | Anthropic harness V2 vs solo ($124.70 vs $9) |

- At 70%, the run writes a STATUS.md note and continues. At 100%, it stops and escalates, like any other rail.
- Budgets are backstops: token spend explained ~80% of performance variance in Anthropic's research system, so tight caps cost quality. The stall rails catch loops.
- Phase 0 budget: one uncapped calibration issue, run as a single agent and through the current pipeline. Then 6 to 8 issues x 2 arms, each run capped at 3x its arm's calibration figure. The whole eval is capped at about 20x the calibration pipeline run and at 25% of either plan's weekly allowance, whichever comes first.

### 5.12 Skill lineage: keep the concepts, own the skills

Most of the main chain is vendored from [mattpocock/skills](https://github.com/mattpocock/skills) (MIT): copies of upstream `6f7f783`, ten of them with local edits. Several now conflict with the factory's gates. The concepts stay. The skills become owned forks, edited against the gates and this research, and are no longer re-synced. Upstream becomes a reading list: when it changes, read the diff and port an idea only if it passes the eval. Each fork keeps its attribution and the MIT notice.

| Skill | Concept kept | Conflict today | Change |
|---|---|---|---|
| `grilling`, `grill-me`, `grill-with-docs` | Interview until decisions are settled; facts go to subagents, decisions to the human; GLOSSARY and ADRs stay current | Ends at shared understanding with no verifiable contract; three near-aliases of one primitive | Merged into `requirements-gathering`, whose exit condition is a complete §5.3 contract: measurable objective, AC with commands and pass conditions, door type, risk tier, baseline |
| `to-spec` (edited) | Turn the conversation into a spec of record on the tracker | Template has no acceptance criteria or verification, against `AGENTS.md:127` | Renamed `formalize-spec`. Template becomes §5.3 (Phase 3) |
| `critique-plan` | Check a plan against the domain model, ADRs and glossary before code | Checks a ticket plan, not a verification contract | Renamed `critique-spec`. Adds the spec lint (§5.3) and checks only against concrete artifacts (Phase 3) |
| `to-tickets` | Thin vertical slices with blocking edges | "Each slice is sized to fit in a single fresh context window" | Renamed `to-change-plan`. Becomes a change plan: reviewable, revertible stacked slices, tidying separate from behaviour, executed by one builder (§5.4) |
| `implement-spec` | Work a dependency graph through to done | Fresh implementer per ticket in parallel worktrees, a merger agent, a one-pass fix by a fresh agent, no prove-it, no model named | Retired and folded into `implement` (decided 2026-12-04, Phase 4) |
| `implement` | Small loop: tdd at agreed seams, fast checks, review, commit | No gate checks; one ticket at a time (Phase 1 restored the worktree step) | Becomes the builder's skill (decided): runs one change or a whole change plan in order, with tdd at agreed seams and gate checks per slice; review and verify findings come back to the same session. Gates arrive through enforcers (Phase 2) |
| `tdd` (edited) | Red-green vertical slices | "No test is written at an unconfirmed seam" blocks unattended runs | Seams are agreed in the spec, so unattended runs proceed (Phase 7) |
| `diagnosing-bugs` (edited) | Reproduce, isolate, fix | None found | Add pstack's rule: the failing repro commit lands before the fix |
| `retro` | After a session, change the environment instead of the code | Its suggestions end up as prose | Becomes the correction loop: each class fixed at the highest pyramid layer (Phase 6) |
| `wayfinder` (edited) | Map a large effort into decision tickets | "Never resolve more than one ticket per session" assumes small contexts | Review after Phase 4, now that compaction handles long sessions |
| `domain-modeling`, `codebase-design`, `improve-codebase-architecture`, `prototype` | Shared domain language, deep modules, prototypes that settle design forks | None found | Keep; they serve pyramid layer 1 |
| `ask-matt` (edited) | Route to the right skill | Overlaps `claude/skills/router` and `review` | Merge into one router (Phase 1) |
| `handoff`, `research`, `teach`, `triage`, `wizard`, `wait-what`, `to-questionnaire`, `writing-for-agents` | Various | Off the critical path | Keep as-is until the eval or a correction says otherwise |

Rules for owning the forks:
- Each fork is changed one skill per change, with its own verification.
- The Phase 0b eval judges each rewrite against the version it replaces. A rewrite that does worse is reverted, as gstack does with skills that lose to a plain prompt.
- `ai-agents/README.md` and `SKILL-OWNERSHIP.md` record each skill as "forked from mattpocock/skills at `6f7f783`, locally owned", and the re-sync instructions go.
- Renames (decided 2026-12-04): the grilling skills become `requirements-gathering`, `to-spec` becomes `formalize-spec`, `critique-plan` becomes `critique-spec`, and `to-tickets` becomes `to-change-plan`. Other names stay unless the concept changes. A rename updates every reference, and the README skills-table drift test must pass.
- The `implementer` agent retires with `implement-spec` (decided 2026-12-04): a fresh writer per ticket is the role the factory drops. Its skill's rules stay as per-language rule packs for PowerShell, C# and Bicep, loaded for any writer that edits those files. Its "stop and ask before adding a mode parameter" rule becomes a question settled in the spec.

---

## 6. Implementation plan

Each phase is itself a small change with a verification step. The order puts measurement first so that later phases are judged on data.

| Phase | Change | Verify by | Closes |
|---|---|---|---|
| 0a. Verification environment | A cloud environment that can run this repo's checks: pwsh, Pester and Neovim, matching CI's Linux shard (`.github/scripts/Invoke-PesterShard.ps1`). A verification skill for this repo: feature map plus commands for Pester shards, `nvim --headless` startup and stylua. | The skill runs end to end on `main`, and one seeded mistake per feature area makes it fail. | Prerequisite for every phase |
| 0b. Baseline eval | Replay 6 to 8 closed issues with merged PRs, from the parent commit, through a single agent and through the current pipeline. Score with a blind judge. | Metrics recorded for both arms: AC pass rate, changed lines vs. the reference, out-of-scope lines, review rounds, plan usage, wall time. | (measurement) |
| 1. House-keeping | Fix the drift in G8: stale ADR references, GLOSSARY, the `implement` worktree step and router overlap. Record the vendored skills as owned forks and drop the re-sync instructions (§5.12). | `git diff --check`; grep shows no references to missing skills; existing Pester suites green. | G8 |
| 2. Gates with enforcers | Add the §4.1 gates and a rule-to-enforcer table to `ai-agents/AGENTS.md`. Update `_shared/review-rubric.md` and `lenses.md`: health floor, introduced vs exposed, nits, scope lens, workaround as blocking, comment lens (gate K), repro command required. Add a guard that stops agents committing or pushing on the default branch, with an opt-out for small dotfiles tweaks (decided 2026-12-04). | Seeded fixture diffs (scope creep, introduced workaround with a justifying comment, exposed debt, narration comments) each get the expected verdict. | G4 |
| 3. Spec contract | Merge the grilling skills into `requirements-gathering`. Rename `to-spec` to `formalize-spec` and apply the §5.3 template. Rename `critique-plan` to `critique-spec` and add the spec-lint checks. One change per skill. | Lint rejects 3 fixture specs (missing AC command, missing baseline, unsigned one-way door) and accepts 1 good one. | G1 |
| 4. Change plan + single builder | Rename `to-tickets` to `to-change-plan` and rework it around slices that are reviewable stacks. Fold `implement-spec` into `implement`, executed by one builder. Route review and verify findings back to the same builder; `fix-findings` becomes the fallback. | The Phase 0b eval shows AC pass rate ≥ baseline and plan usage ≤ baseline. If it regresses, revert the routing. | G2, G3 |
| 5. Risk-tiered verification | Add the tier to the spec. `refine-until-ready` and `prove-it` scale depth by tier. | The eval shows T0 runs skip the verifier with no drop in AC pass rate. T1 fixtures are caught. | G5 |
| 6. Correction loop | A `/correct`-style skill: mine reverts, review findings, repeated corrections and workaround comments; group them into classes; fix each class at the highest layer, one class per change; keep the rule-to-enforcer table current. | Run on this repo's history. Each new check fails on the recorded past mistake and passes on `main`. | Pyramid layers 1 and 2 |
| 7. AFK mode | Pre-agreed seams in the spec unblock `tdd`. Two scheduled human gates, spec and merge. Add the stop rails and budget from §5.8 and §5.11. Wire the advisor escalation. | An end-to-end unattended run on one eval issue completes, or stops cleanly at a rail with an accurate STATUS.md. | G6, G7 |
| 8. Cross-model hardening | Fix the Codex findings-store write path. Run the Pi review path live once. | The reviewer on Codex writes findings that the builder consumes in an eval run. | G9 |
| 9. Harness assumption register | Add `docs/agents/harness-assumptions.md`, with one row per factory component: the assumption, the evidence, and "delete when…". Re-run the eval on each new model and delete components that no longer help, as gstack does with skills that lose to a plain prompt. | The register exists and the eval reports per-component ablation. | Keeps the setup getting simpler |

Phase 0b issue set (confirmed 2026-12-04), as merged PR / issue, changed lines / files, and tier. Issue #292 is the uncapped calibration run.

| PR / issue | Subject | Size | Tier |
|---|---|---|---|
| #313 / #292 | PowerShell setup | 171 / 3 | T0 |
| #274 / #239 | README skills-table drift test | 51 / 3 | T0 |
| #86 / #44 | False greens | 8 / 1 | T0 |
| #154 / #143 | Neovim Bicep LSP | 35 / 4 | T0 |
| #273 / #238 | winget refactor | 207 / 3 | T0 |
| #285 / #240 | setup.sh Codex hooks | 239 / 4 | T1 |
| #182 / #177 | Pi guardrails false block | 152 / 5 | T1 |
| #271 / #263 | AI-reference scan | 314 / 15 | T1 |

Phase 0a status (2026-12-04). The verification skill is `.agents/skills/verify-dotfiles/` (Codex and Pi read `.agents/skills/`; `.claude/skills/verify-dotfiles/` points Claude Code at it). Its `verify.ps1` runs CI's Linux jobs as checks (`pester`, `nvim`, `stylua`, `shellcheck`, `pssa`, `setup-sh`) plus `doctor`, with JSON output and exit codes 0, 1 and 2. Done: on `main` (cdd0a99) every check passes end to end, with CI's test counts, and each of the six checks fails on a seeded mistake. The `dotfiles` cloud environment's setup script installs the toolchain in about two minutes. What matching CI took:
- CI's Ubuntu jobs run on Ubuntu 26.04 with Pester 5.9.0 and PSScriptAnalyzer 1.25.0. The PowerShell Gallery needs three hosts allowed: `www.powershellgallery.com`, `cdn.powershellgallery.com` and `devopsgallerystorage.blob.core.windows.net`.
- The config-hook suites need git 2.54 or later; Ubuntu 24.04 ships 2.43. git and stylua come from conda-forge into `/opt/factory-tools`, off the system `PATH`.
- With `TERM=linux` and no terminal, pwsh reports a console width of -1 and `Format-Table` output is empty, which fails a StagingNote test. Test runs drop `TERM`, as on CI.
- GitHub release downloads are blocked, so Neovim 0.12.6 is built from its source tag. Each dependency tarball is rebuilt with `git archive | gzip -n`, which reproduces GitHub's archive byte for byte, and checked against the SHA256 in `cmake.deps/deps.txt`.
- As root with `HOME=/root`, `Split-Path` returns no parent for home, which fails a TestSafety test, and two file-permission tests skip. Test runs get a scratch `HOME` in `~/.cache`.

Phase 0b status (2026-12-04). Done for all 8 issues. The harness, prompts and raw results are in [`evals/factory-baseline/`](../../evals/factory-baseline/). Each arm started from a history-free snapshot of the PR's parent commit; Opus built both arms. The pipeline arm ran the current flow: implementer with `tdd`, then review lenses (Sonnet; Security on Opus when the diff touches a guardrail or hook), validators, and one fixer that fixed every validated finding, as `implement-spec` step 7 says. An Opus judge saw both trees under coin-flip labels, the issue, frozen AC and the reference PR. Hidden tests are the reference PR's changed test files run against each arm. Cost is the API-equivalent price of each agent's transcript. Time is agent seconds; for the pipeline it is the critical path (implement, slowest lens, slowest validator, fix).

| Issue | Ref lines | Single: lines / AC / out of scope | Pipeline: lines / AC / out of scope | Hidden tests (single, pipeline) | Judge prefers | Single $ / s | Pipeline $ / s |
|---|---|---|---|---|---|---|---|
| #292 | 171 | 198 / all / 0 | 198 / all / 9 | n/a | single | 3.50 / 646 | 9.67 / 1235 |
| #239 | 51 | 337 / 4 of 4 / 0 | 439 / 4 of 4 / 11 | 47/50, 47/50 | pipeline, small margin | 5.04 / 1894 | 12.31 / 2024 |
| #44 | 8 | 9 / 6 of 6 / 0 | 17 / 6 of 6 / 4 | 14/14, 14/14 | pipeline, near tie | 1.24 / 292 | 3.82 / 641 |
| #143 | 35 | 30 / 4 of 6 / 0 | 195 / 5 of 6 / 3 | none in the PR | pipeline | 1.77 / 297 | 7.32 / 880 |
| #238 | 207 | 186 / 5 of 5 / 0 | 264 / 5 of 5 / 3 | 0/1, 0/1 | pipeline | 1.40 / 393 | 7.71 / 1587 |
| #240 | 239 | 255 / 6 of 6 / 0 | 327 / 6 of 6 / 0 | 59/62, 60/62 | pipeline | 4.35 / 891 | 15.70 / 3453 |
| #177 | 152 | 288 / 6 of 6 / 6 | 614 / 6 of 6 / 240 | 21/49, 21/49 | single, close | 2.49 / 822 | 11.17 / 1951 |
| #263 | 314 | 345 / 5 of 5 / 28 | 350 / 4 of 5 / 95 | 250/318, 246/318 | single | 7.79 / 1171 | 13.97 / 3156 |

Totals: single $27.58 and 6406 s; pipeline $81.67 and 14927 s (3.0x the cost, 2.3x the time); judges $6.93. The judge preferred the pipeline on 5 of 8 issues and the single agent on 3. Each pipeline ran one review round.

What the runs show:
- The pipeline's wins came from review findings about tests and unverified claims: a missing pwsh check (#240), a languageId question the single agent left unrecorded (#143), and an exit-code guard (#44).
- Two of its three losses trace to fixing every finding. The #177 fixer rewrote the live Claude hook to satisfy a parity finding (about 240 out-of-scope lines). The #263 fixer added fail-closed handling that no AC asked for.
- Review severity and judge severity disagreed on #177: the review rated quote cross-pairing and `git clean -Xdf` as blocking, while the judge rated them LOW in the single arm.
- Fixers met rule conflicts twice with opposite results: #238 kept the repo rule and skipped the finding, and #44 followed the finding and added an em-dash.

Caveats. The orchestrator's own tokens are not counted. There was no Codex reviewer. Hidden tests are partial on Linux, and on #177 and #263 most hidden failures come from renamed functions or a changed harness interface, so they do not measure behaviour. Wall times include CPU contention from parallel runs, which also caused one flaky setup-sh test. The fixer brief was corrected during the #263 run (its fixer first fixed blocking findings only). #239's issue was partly stale at its parent commit, and its starting commit already failed the analyzer. A user memory note on code comments reached several agents.

## Phase 1 and 2 status (2026-12-04)

Phase 1 is done. Superseded ADRs now say what replaced the skills they name. GLOSSARY drops the fleet launcher terms. `implement` has its branch-off step back. One portable `router` replaces `ask-matt`, the Claude-only `router` and `review`. The mattpocock skills are recorded as owned forks, with upstream's MIT notice. `implement-spec` names a model for each subagent.

Phase 2 is done:
- `ai-agents/AGENTS.md` states gates V, H, S, C and K, with a rule-to-enforcer table.
- The rubric adds the `health` and `scope` blocking criteria. A finding blocks only with checkable evidence. Non-blocking findings are labelled `Nit:`. Exposed problems become `needs-triage` follow-ups.
- `code-review` runs the checks on the merge-base when the head shows a failure, and raises a worse result as `health`. A new always-on Scope lens and a Comments lens (gate K) run alongside the others.
- `implement-spec`'s fixer fixes only blocking findings. In Phase 0b, fixing every finding caused two of the three losses.
- The destructive-git guards stop a commit or push on the default branch: Claude asks, and Codex and Pi block. A repo opts out with `git config agent.allowDefaultBranch true`, and only the user may set that key.

The four seeded fixtures in [`evals/review-gates/`](../../evals/review-gates/) each got the expected verdict on one Sonnet run: scope creep, an introduced workaround with a justifying comment, and narration comments were blocked, and a minimal change that only exposes debt passed with two follow-ups. One reviewer acted as every lens in one context, so the run checks the contract's wording but not `code-review`'s dispatch, and n is 1 per fixture.

## Phase 3 status (2026-12-04)

Phase 3 is done, one commit per skill:
- `grilling`, `grill-me` and `grill-with-docs` are merged into `requirements-gathering`. For work to build, it is done only when the §5.3 contract is settled; then `/formalize-spec` writes the spec.
- `to-spec` is now `formalize-spec`. It captures the baseline on the default branch, writes the spec in `SPEC-TEMPLATE.md` (§5.3), and asks for the sign-off on a one-way door before it publishes.
- `critique-plan` is now `critique-spec`. Its new step 1 lints the spec against the template and sends a rejected spec back to `formalize-spec` before any critic runs. The lint is instruction-only, so it works where new scripts can't run; it is a candidate for a script later.

The four specs in [`evals/spec-lint/`](../../evals/spec-lint/) each got the expected verdict on one Sonnet run, one context per spec: the good spec passed, and the specs with a missing AC command, a missing baseline and an unsigned one-way door were rejected for that rule. n is 1 per spec.

## Phase 4 status (2026-12-04)

Phase 4 is done, one commit per skill:
- `to-tickets` is now `to-change-plan`. A spec's plan is an ordered stack of slices, each one thing (tidy, behaviour or cleanup), with its own tests and acceptance criteria, sized for review and rollback (about 100 lines; over 400 lines or 10 files needs a reason). It goes in the spec's Change plan section. Tickets are published only for work with no spec, such as a `techdebt` finding set.
- `implement-spec` is folded into `implement`, which is now the single builder: it works the slices in order, test-first at the agreed seams, runs each slice's acceptance criteria and the health floor before committing it, and ends with `refine-until-ready --cap 3`.
- Review and verify findings go back to the builder: when the builder calls `fix-findings`, it fixes the units itself. Fresh fixer subagents are the fallback for a change this session did not build, a lost context, or a fix that needs a redesign.
- The `implementer` agent stays until Phase 7, because `chief-orchestrator` still dispatches it.

The check re-ran four Phase 0b issues (#177, #263, #240, #292: the three where fixing every finding hurt, plus the costliest win) with an Opus builder from the same snapshots. One Sonnet reviewer per round acted as every lens, and blocking findings went back to the same builder. An Opus judge compared each result blind with the baseline's pipeline arm. Raw results are in [`evals/factory-baseline/results/phase4/`](../../evals/factory-baseline/results/phase4/).

| Issue | AC: builder / pipeline | Out of scope: builder / pipeline | Review rounds | Judge prefers | Build + fix $: builder / pipeline |
|---|---|---|---|---|---|
| #177 | 6 of 6 / 6 of 6 | 5 / 260 | 1 | builder | 4.71 / 7.16 |
| #263 | 5 of 5 / 4 of 5, 1 partial | 2 / 110 | 1 | builder | 7.02 / 10.37 |
| #240 | 6 of 6 / 6 of 6 | 0 / 0 | 2 | pipeline | 6.20 / 11.58 |
| #292 | 4 of 4 / 4 of 4 | 0 / 9 | 1 | builder | 4.05 / 7.11 |

Both gates hold: the acceptance criteria pass rate is 21 of 21 against the baseline's 20 of 21, and build plus fix cost $21.98 against $36.22. The routing stays.

What the run shows:
- The builder stays in scope. Its out-of-scope lines total 7, against about 379 for the pipeline, whose fixers caused most of theirs.
- The routing ran once. #240's review found untested error branches; the same builder added three tests in one commit, and round 2 passed.
- The single reviewer missed two MED problems that the judges found: a quote cross-pairing bypass in #177, and a SessionStart hook registered where pwsh is absent in #240. The baseline's multi-lens review had flagged the #177 bypass class. The loss on #240 comes from this miss.

Caveats. One run per issue, on four issues. The review was one Sonnet context with the current rubric, not `code-review`'s lenses and validators, so its cost ($1.53 over five rounds) and its misses do not compare with the baseline's review. The builder followed the Phase 2 rule of fixing blocking findings only, so the scope gain is not the routing's alone. The #240 build figure includes its fix round, because one transcript holds both.

## Phase 5 status (2026-12-05)

Phase 5 is done. The risk tier was already in the spec template (Phase 3), so the work went into the three skills that verify:
- `prove-it` sets the depth by tier and defines the verifier. T0 has no separate verifier: the builder's slice gate checks are the evidence. At T1 fresh verifiers run each criterion's case on base and branch, one Haiku verifier for all the mechanical criteria and one Sonnet verifier per judgment criterion (decided 2026-12-05 after run 9 of the Phase 7 eval; revisit if a shared verifier misses a criterion), and return one evidence row per criterion; a failure is a blocking finding, and a criterion that passed on base is a regression. T2 adds Opus for judgment and a human review of the evidence before merge.
- `refine-until-ready` skips the prove step at T0, starts the verifiers on cycle 1 at T1 and T2, and reruns their cases each later cycle. A new verify rail stops the loop when a criterion still fails after two fix attempts.
- `implement` records each criterion's command and result as the T0 evidence, and at T2 reports the human gate and opens any PR as a draft. The chain now runs `prove-it` on its own only for a T0 change someone wants proof of.
- Review depth stays the same at every tier (decided 2026-12-05), though the Phase 4 run's one-context reviewer missed two MED bugs on T1 issues.

The check:
- T1 fixtures are caught. [`evals/verify-tiers/`](../../evals/verify-tiers/) holds three seeded T1 changes whose own tests pass while one acceptance criterion fails on the branch: the two bugs the Phase 4 reviewer missed (quote cross-pairing in a guard, a pwsh hook registered without pwsh) and a dropped default. One Haiku verifier per criterion got all 10 results right: the 3 seeded failures failed, each flagged as a regression, and the 7 other criteria passed, including every criterion of a fourth, correct change.
- T0 runs skip the verifier with no drop in AC pass rate. Phase 5 does not change the T0 path, so this rests on the Phase 4 run of #292, the one T0 issue: no verifier ran, and it passed 4 of 4 acceptance criteria, as the baseline did.

Caveats. One run per criterion. The fixtures are small shell scripts, and their pass conditions are mechanical, so the judgment verifiers (Sonnet at T1, Opus at T2) were not exercised. The Phase 7 run 9 exercised the Sonnet judgment verifier at T1. A verifier catches only what an acceptance criterion states: the two Phase 4 misses are caught here because the fixture specs name those cases, so the spec stage must still think of them.

Deferred, revisited per model release: long-lived leads, build swarms, persona roles.

Optional: a read-only `bug-bash` swarm skill, made of fan-out hunters plus dedupe and validator. It is the one place swarms pay off today.

---

## 7. Decisions

Recorded in the [ADR](../adr/software-factory-principles-and-gates.md):

- A change that meets its objective with neutral health is approvable. Health >= baseline is the gate; improvement is the aspiration.
- The factory serves every repo the owner writes code in (see §5.9). The first pilot is this repo only.
- Human gates: spec approval and merge, plus the event-driven gates in §5.10.
- Review and verify findings go back to the same builder.
- pstack: borrow the seven ideas in §3; don't install the plugin.
- Budget: §5.11.
- Rules are enforced at the highest layer of the inverted pyramid that can hold them, and corrections become checks (§4.3).
- Comments only for what code can't say (gate K).
- Tensions T1 to T5 are resolved as recommended in §4.2. Only introduced, blocking, reproducible findings must be fixed; nits are labelled and never block.
- Skill renames: `requirements-gathering`, `formalize-spec`, `critique-spec`, `to-change-plan` (§5.12).
- The skills vendored from mattpocock/skills become owned forks: the concepts stay, the skills change to fit the gates, and upstream is no longer re-synced (§5.12).

---

## Sources (primary where reachable)

Anthropic
- Harness design for long-running apps (2026-03-24): https://www.anthropic.com/engineering/harness-design-long-running-apps
- Patterns and problems in emerging multiagent systems (2026-08-13): https://anthropic.com/research/multiagent-systems
- The advisor strategy (2026-04-09): https://claude.com/blog/the-advisor-strategy
- Subagents in Claude Code (2026-04-07): https://claude.com/blog/subagents-in-claude-code
- Building effective agents: https://www.anthropic.com/engineering/building-effective-agents
- How we built our multi-agent research system: https://www.anthropic.com/engineering/multi-agent-research-system
- Effective harnesses for long-running agents: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents
- Claude Code best practices: https://code.claude.com/docs/en/best-practices

OpenAI (search results only; these pages were blocked in this session)
- DevDay 2026: https://openai.com/devday/2026/
- Follow goals in Codex: https://developers.openai.com/codex/use-cases/follow-goals
- Codex subagents: https://developers.openai.com/codex/subagents
- Navier-Stokes solution: https://openai.com/index/navier-stokes-solution/

Others on multi-agent and factories
- Cognition, Don't build multi-agents: https://cognition.ai/blog/dont-build-multi-agents
- Cognition, Multi-agents: what's actually working: https://cognition.ai/blog/multi-agents-working
- StrongDM software factory: https://discover.strongdm.com/blog/the-strongdm-software-factory-building-software-with-ai
- Minecraft agents (Tom's Hardware): https://www.tomshardware.com/tech-industry/artificial-intelligence/ai-agent-swarms-unleashed-in-minecraft-to-build-a-thriving-civilization-50-agent-teams-fail-after-falling-into-paralyzing-bureaucracy

Lauren Tan and pstack
- 70ki8suda, summary of the "All Code Is Slop (Except Mine)" talk and pstack (inverted pyramid): https://70ki8suda.com/en/knowdes/agent-engineering-setup#pyramid
- Lauren Tan, The Complete Guide to pstack Pt. 1 (X, 2026-08-31): https://x.com/poteto/article/2094457600259842065
- Flavio Copes, A deep dive into pstack: https://flaviocopes.com/pstack/

Skill packs
- pstack: https://github.com/cursor/plugins/tree/main/pstack
- gstack: https://github.com/garrytan/gstack
- superpowers: https://github.com/obra/superpowers
- Matt Pocock's skills: https://github.com/mattpocock/skills

Google eng-practices
- The standard of code review: https://google.github.io/eng-practices/review/reviewer/standard.html
- Small CLs: https://google.github.io/eng-practices/review/developer/small-cls.html
- Also the looking-for, pushback and speed pages, and CL descriptions.

Engineering practices
- Microsoft CSE Playbook, pull requests: https://microsoft.github.io/code-with-engineering-playbook/code-reviews/pull-requests/
- Microsoft CSE Playbook, reviewer guidance: https://microsoft.github.io/code-with-engineering-playbook/code-reviews/process-guidance/reviewer-guidance/
- GitLab product principles: https://handbook.gitlab.com/handbook/product/product-principles/
- GitLab iteration: https://handbook.gitlab.com/handbook/engineering/workflow/iteration
- Shopify, great code reviews: https://shopify.engineering/great-code-reviews
- Stripe, online migrations: https://stripe.com/blog/online-migrations
- Stripe Minions: https://stripe.dev/blog/minions-stripes-one-shot-end-to-end-coding-agents
- Meta developer workflow: https://developers.facebook.com/blog/post/2022/11/15/meta-developers-workflow-exploring-tools-used-to-code/
- Meta Diff Risk Score: https://engineering.fb.com/2025/08/06/developer-tools/diff-risk-score-drs-ai-risk-aware-software-development-meta/
- Kent Beck, separate tidying: https://tidyfirst.substack.com/p/management-separate-tidying
- Fowler, preparatory refactoring: https://martinfowler.com/articles/preparatory-refactoring-example.html
- DORA, working in small batches: https://dora.dev/capabilities/working-in-small-batches/
- DORA 2024 report: https://dora.dev/report/2024
- Google SRE error budget policy: https://sre.google/workbook/error-budget-policy/
- Thoughtworks Radar, complacency with AI-generated code: https://www.thoughtworks.com/radar/techniques/complacency-with-ai-generated-code
- Uber uReview: https://www.uber.com/blog/ureview/
- Amazon 2016 shareholder letter (one-way and two-way doors): https://www.aboutamazon.com/news/company-news/2016-letter-to-shareholders

Caveat: the OpenAI pages, the Minecraft report, cognition.ai and the GitHub blog were read from search snippets only.

## Phase 6 status (2026-12-05)

Phase 6 is done. `retro` is now the correction loop: it mines reverts, fix commits, findings-store findings, repeated user corrections and workaround comments; groups mistakes seen twice into classes; picks the highest layer for each; and lands one class per change, with the check failing on the commit that made the mistake and passing on its parent. It deletes the prose rule the check replaces and updates the rule-to-enforcer table.

The run on this repo found one class to land first: instructions that name a skill that does not exist. Renames left such references behind more than once (the `ultracode` references in 3c769c5, and the Phase 4 rename 0f24fa5, which left `/to-tickets` in the router). `tests/skill-references.Tests.ps1` checks every slash command, Skill tool call and `SKILL.md` link in the agent instructions. It fails at 0f24fa5 and passes at its parent; it also failed on the branch head until the router fix in the same commit. It catches slash references only, so the bare `ultracode` mentions 3c769c5 removed would not have tripped it.

The second class, stale repository paths in Markdown, landed as `tests/doc-paths.Tests.ps1`. It fails at the parents of cbf260a and 9965d1b on exactly the paths those commits fixed, and passes on the branch head. A path in a runtime home folder, such as the `~/.codex` claim #149 fixed, is outside what a repository check can see.

## Phase 7 status (2026-12-05)

Phase 7 is done.
- Seams: `tdd` treats the test seams in an approved spec's Decisions section as agreed, and a missing seam is a spec change.
- Budget: the spec's Risk tier section may set `Budget:` in minutes; the defaults are 60 for T0, 120 for T1 and 240 for T2, a little over 2x, 5x and 15x the median single-agent time in the Phase 0b eval (about 14 minutes). Wall time is the budget, because a run cannot read plan usage while it runs.
- Rails: the `refine-until-ready` rails stand; its `verify` and `no progress` rails act as the stall detector. The orchestrator adds the deadline, with a note at 70%, and stops on any rail, question or spec change, writing `STATUS.md` and, for a GitHub spec, an issue comment and the `ready-for-human` label (`docs/agents/issue-tracker.md`).
- Advisor: the builder consults a read-only Fable 5.2 advisor at most twice per spec, and a Sonnet builder stopped at the `verify` or `cap` rail is escalated once to Opus 5.5.
- Orchestrator: `ai-agents/agents/factory-orchestrator.md`, run as `claude --agent factory-orchestrator -p`. It edits no code and ends with a draft PR or a clean stop. `chief-orchestrator` and the `implementer` agent stay for attended multi-domain work.
- `implement` and `prove-it` no longer set `disable-model-invocation`: Claude Code bars such skills from the Skill tool and from a subagent's preload, so an unattended builder could not start.

The eval (`evals/afk/`) ran issue #238 four times. Runs 1 to 3 stopped cleanly with an accurate `STATUS.md`, each under $0.30. Run 1 found the invocation flag. Runs 2 and 3 found that a `dontAsk` allowlist denies any Bash command with a shell expansion. Run 4, with `bypassPermissions` in a throwaway sandbox, completed Ready in about 7 minutes for about $0.39, against $1.40 for the Phase 0b single-agent run of the same issue, and every acceptance criterion passes when checked afterwards. Its review was not independent: the cloud environment caps subagent nesting at one layer, so the builder reviewed its own diff. `refine-until-ready` now stops at a `review` rail in that case. An unattended run needs prompt-free shell access (the sandbox with auto-allowed Bash on Linux, macOS or WSL 2; auto mode on native Windows) and a subagent depth of at least 2. Runs 5 and 6 raised the depth to 3. In both, the Sonnet builder cut the review short: run 5 briefed one reviewer of its own, and run 6 called `code-review` but bundled its lenses into two subagents and skipped validation. The orchestrator now counts Ready only with each cycle's `code-review` verdict and lenses, and run 6 stopped at the `review` rail on exactly that. Run 7 moved the loop to the orchestrator (12c299c), which sends findings to the builder with SendMessage. It completed Ready for about $0.92 and ran validation, but the Sonnet orchestrator still bundled the lenses two per subagent. In four runs every Sonnet session that ran the review shortened `code-review`, which is the missed-stop evidence the roles table names, so the unattended orchestrator moved to Opus 5.5 at medium. Run 8 with it completed Ready in about 17 minutes for about $3.13: one subagent per lens (Docs and Comments shared one), a validation pass, three confirmed blocking findings sent to the same Sonnet builder, two fixed and one rejected with a reason, and AC1 to AC5 passing. The orchestrator is $1.83 of that. Run 9 was the first T1 run, on issue #177 (a safety guard's matching logic): Ready after two review cycles in about 11 minutes for $6.08, against $2.49 for the single-agent baseline. The verify step ran with the tier's models, a Haiku verifier for the mechanical criteria and a Sonnet one for the judgment criterion, each on base and branch at proof level 4, though one Haiku verifier took four criteria where `prove-it` asks for one each. The two verifiers cost $0.16 of the run. Review caught a JavaScript-versus-.NET regex gap in the ported scrub; it missed a quote cross-pairing gap that the source guard shares, which no criterion named, so no verifier could catch it either. Run 10 ran the same issue at T2 with an added criterion for that gap: Ready in about 18 minutes for $7.78, with an Opus verifier for the judgment criterion. The owner's evidence review took 5 to 15 minutes and said merge, but the change let a command after an escaped carriage return through, the gap run 9's review had fixed; a probe outside the spec's cases found it. An evidence table can only show what the criteria name, so a human review of it adds little for an input class nobody listed. That gap was the second instance of one mistake, so a parity test across the Claude, Codex and Pi guards now catches the class. Run 11 repeated run 10 with that parity test in the base commit: the builder wrote the escape right on its first slice to keep the parity cases green, and every criterion and the later probes passed, for $9.92 in about 21 minutes. A check in the codebase stopped the mistake that review had caught once and missed once. Orchestrators had bundled lenses in four runs, so the `factory-orchestrator` agent got a PreToolUse(Agent) hook that denies a subagent carrying two lenses. Run 12 repeated run 11 with it installed at user level, because a `-p` session skips a project-level agent's frontmatter hooks: the hook ran on all 37 Agent calls and denied none, and every cycle ran its eight lenses as eight subagents, for $12.78 in about 34 minutes. Its third cycle reported a fixed finding as still absent after the second cycle's fix commits had reverted that fix. From then on, a later cycle runs an earlier-fixed finding's check again only when the previous cycle's fix commits changed that finding's code or the test that proves its fix, and trusts the earlier status otherwise. Run 13 tested it: Ready for $13.40 in about 36 minutes, with every criterion passing. Its second cycle reran the checks of the five test fixes from the first, but the orchestrator never updated the findings store after the first review, so each `fix_test` lived only in its own context. The orchestrator now writes each cycle's fix results to the store. Run 14 ended Ready after one cycle for $6.51 with no blocking finding, so that step did not run.

## Phase 8 status (2026-12-05)

Done for Codex. Pi is deferred as low-priority future work.
- Store write path: the Codex findings store is `~/.codex/findings-store/`, listed in `codex/config.toml`'s `[sandbox_workspace_write] writable_roots`, and setup creates it. Codex keeps `.agents/`, `.codex/` and `.git/` in the workspace read-only, so the store cannot live there.
- Live check (`evals/afk/results/2026-12-05-phase8-codex/`): on run 14's branch with a seeded bug, a Codex `code-review` in the `workspace-write` sandbox wrote ten findings to its store and found the bug as blocking. `fix-findings` in Claude fixed the three blocking findings from that store, for $1.28, and wrote the results back.
- Roles (decided 2026-12-05): Claude Code is the main harness and Codex is the second-opinion reviewer. While Claude is the main harness, Codex reviews and hands over findings and does not fix or commit. The Codex `fixer` role in `codex/config.toml` stays for running Codex as the main harness; its sandbox keeps `.git` read-only, so a Codex commit needs approval.
- Found on the way: the shared conventions file pushed Codex's instructions over `project_doc_max_bytes`, which is now 65,536. `code-review`'s second-opinion question stops an unattended Codex run unless the brief answers it.
- Pi: deferred as low-priority future work. A live run needs a provider sign-in in Pi.

## Phase 9 status (2026-12-05)

In progress. [`../agents/harness-assumptions.md`](../agents/harness-assumptions.md) lists each factory part with its assumption, its evidence from the eval runs and the condition for deleting it. The ablation tested the review parts with review-only runs on one seeded branch, because every recent full run ends Ready with every criterion passing: two runs for each of six arms, $53.37. No arm lost a seed the baseline found. A Sonnet orchestrator was cheapest but less strict, so the Opus orchestrator stays; bundled lenses and fewer lenses lost nothing, which is not yet enough to delete them. The validation pass stays: given five planted false claims, it refuted all five, and runs without it blocked on all five. Results are in `evals/afk/results/2026-12-05-ablation/grade.md`. The Codex second opinion's MCP route no longer works on Codex 0.174.0, which has no MCP server mode, so reviews call `codex exec` read-only.
