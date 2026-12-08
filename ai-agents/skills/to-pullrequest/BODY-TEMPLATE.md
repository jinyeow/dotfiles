# PR body template

Use this template for the PR body when the repository has no PR template of its own.

```markdown
## Summary

<diagram, diff-sketch, or tree>

## Evidence

| Criterion | Verification run | Exit | Key output | Base |
|---|---|---|---|---|
| AC1 | `<command that runs the tool as it ships>` | <code> | <the lines that meet the pass condition> | <base result, at T1 and T2> |

<details><summary>Full transcript</summary>

```text
<the Verification run output>
```

</details>

## Merge Danger

**Door:** <one-way or two-way>

<optional: description>

**Blast Radius:** <one-word description>

<optional: potential ramifications of merge>
```

## Sections

Skip all preambles and keep prose brief. Use the domain language from `GLOSSARY.md` when the repository has one.

### Summary

Pick the smallest view that makes the key point clear.

- Show logic or an algorithm as pseudocode:

```text
on(save)
  if content is unchanged
    return cached result
  write new content
  return fresh result
```

- Show runtime control flow as a call tree:

```text
submitForm
  createSession
    persistPrompt
    launchAgent
  navigateToSession
```

- Show UI structure as a component tree, including state and module boundaries that matter:

```text
<SessionPage> (apps/example/src/routes/session.tsx)
  useSessionEvents()
  <SessionToolbar>
    <RunSkillButton> (packages/ui)
```

- Show file responsibility or a broad refactor as a shallow file tree:

```text
src/
├── commands/       # parses user actions
├── sessions/       # owns session state
└── transport/      # sends API requests
```

- Show component interaction, control flow, or data flow with Mermaid:

```mermaid
sequenceDiagram
    participant User
    participant UI
    participant Daemon
    User->>UI: choose command
    UI->>Daemon: send expanded prompt
    Daemon-->>UI: stream result
```

- Use `diff` when the point is what changes and the surrounding shape already exists. Match the diff shape to the topic.

For a component change:

```diff
 <SessionPage>
   useSessionEvents()
   <SessionToolbar>
+    <RunSkillButton />
   <SessionTimeline>
+    <SkillResultCard />
```

For a file-layout change:

```diff
 src/
 ├── commands/
+│   └── show-me.ts       # expands the slash command
 ├── sessions/
-└── transport.ts
+└── transport/
+    ├── client.ts
+    └── stream.ts
```

For a call-tree or call-stack change:

```diff
 submitForm
   createSession
     persistPrompt
+    expandSkillMention
     launchAgent
-  navigateToSession
+  navigateToSession
+    subscribeToEvents
```

For a state or control-flow change:

```diff
 on(save)
-  write content
+  if content is unchanged
+    return cached result
+  write new content
+  invalidate cache
```

- Show the whole block when most of it is new, when omitted context would hide ownership or order, or when the user needs a copyable target shape:

```ts
function expandSkill(command: string): string {
  const skillName = command.slice(1);
  return `use the ${skillName} skill`;
}
```

#### Guidance

Place each visual next to the short text it supports. Keep only the calls, files, props, states, and boundaries needed to answer the user's current question or the options to resolve the current discussion point.

You may use one of these, you may use several, it is unlikely you will use all of them. Use your judgement and don't overwhelm the user.

### Evidence

One row per acceptance criterion, from a Verification run: the tool as it ships, driven through its public surface in the criterion's scenario. Give the command, its exit code, the output lines that meet the pass condition, and at risk tier T1 and T2 the base result. Take the rows from the `prove-it` verifiers or, at T0, the builder's slice gate checks. A criterion marked `after merge` shows as pending.

A test run is a regression guard. Name the tests that guard the change, but a test result never fills a row.

Put the full transcript in the collapsed block. Past about 60,000 characters it moves to PR comments, one per criterion, and screenshots of a visual surface go in a PR comment from the `evidence` branch (`to-pullrequest` step 11).

### Merge Danger

Describe whether it's a one-way or two-way door. You can walk back through two-way doors, but not one-way doors. A PR that is cheap to roll back is lower risk. Changes that involve destructive actions or hard-to-reverse decisions are one-way doors.

The blast radius is the potential impact or scope of the changes introduced by this PR. Consider all possibilities. Examples are layout shift, breakages for consumers, mobile responsiveness, etc. When `prove-it` ran, use its safety fact, the consumers it checked and the proof level it reached.

## Credits

Adapted from the `pr` skill in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT), at
commit `6f7f783`. Its Summary visuals and placement guidance come from
[Dex Horthy](https://github.com/dexhorthy)'s
[`show-me`](https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md)
skill (Humanlayer), reproduced almost word for word upstream.
