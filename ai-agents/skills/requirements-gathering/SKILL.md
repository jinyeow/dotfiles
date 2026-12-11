---
name: requirements-gathering
description: Interview the user relentlessly about a plan, decision, or idea until every decision is settled and, for work to build, the spec contract is complete. Records domain terms and decisions in GLOSSARY.md and ADRs when there is a repo. Use when the user wants to stress-test their thinking, gather requirements, or uses any 'grill' trigger phrases.
---

Interview the user relentlessly until you reach a shared understanding. Map this as a **design tree**: every decision branches into the decisions that hang off it.

Work the tree in **rounds**. The **frontier** is every decision whose prerequisites are already settled: the questions you can ask _now_ without guessing at answers you haven't heard yet. Ask the whole frontier in one round: number each question and give your recommended answer. Then wait for the user's answers before the next round.

Format a round like so:

```
❓ **Q1** - **<question title>**: <question body, might be multiple paragraphs, including multiple choices>

➡️ <your recommended answer>

---

❓ **Q2** - **<question title>**: <question body, might be multiple paragraphs, including multiple choices>

➡️ <your recommended answer>
```

Word each question so "yes" accepts your recommended answer.

Each round the user answers reshapes the tree: settled decisions push the frontier outward and unblock questions that depended on them. Recompute the frontier and ask the next round. A question whose answer depends on another question still open in this round belongs to a _later_ round, not this one.

Finding _facts_ is your job, never the user's. When a frontier question needs a fact from the environment (filesystem, tools, etc.), dispatch a sub-agent with a fresh context window to find it; don't ask the user for anything you could look up yourself. The _decisions_ are the user's: put each to them and wait.

## Docs

In a working directory with a repo, also call the Skill tool with "domain-modeling", and keep `GLOSSARY.md` and the ADRs current as terms and decisions settle. With no repo, save nothing.

## Done

When the interview is about work to build, the design tree includes the spec contract in [the spec template](../formalize-spec/SPEC-TEMPLATE.md). It is done only when the frontier is empty and the contract is settled:

- a measurable objective, and the non-goals;
- the public surface the change ships (commands, formats, skill steps), with their inputs,
  outputs and exit codes;
- the door type and why, with the user's sign-off for a one-way door;
- the risk tier and why;
- the commands that make up the baseline and the health floor;
- each acceptance criterion's scenario (its starting state and trigger), Verification run (the
  tool as it ships, run in that scenario), Regression test, and pass condition.

When the interview settles one decision for another skill (a triage, a wayfinder ticket, an architecture candidate), it is done when the frontier is empty.

Either way, nothing is left silently assumed. Do not act on it until the user confirms you have reached a shared understanding. For work to build, `/formalize-spec` turns the result into the spec.
