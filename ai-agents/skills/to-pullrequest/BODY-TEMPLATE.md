# PR body template

Use this template for the PR body when the repository has no PR template of its own.

```markdown
## Summary

<diagram, diff-sketch, or tree>

## Evidence

The evidence covers the acceptance criteria only.

| Scenario | Commit | Exit | Key output | Result |
|---|---|---|---|---|
| AC1-<slug> | <head commit> | 0 | <the scenario's PASS: line> | PASS |

Base rows, from the spec:

| Scenario | Commit | Exit | Key output | Result |
|---|---|---|---|---|
| AC1-<slug> | <base commit> | 1 | <the scenario's FAIL: line> | RED |

| Criterion | Judged by | Passages read | Verdict |
|---|---|---|---|
| AC2 | <who> | <the passages> | MET |

<details><summary>Full transcript</summary>

```text
<the Scenario runner output on the head>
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

Paste the Scenario runner's Evidence rows on the head commit as it prints them: one row per built criterion, with its scenario, the commit, the exit code, the key output and the result. Put the base rows from the spec's Baseline beside them. A `judged` criterion gets a row with who judged it, the passages read and the verdict. A criterion marked `after merge` or `attended` shows as pending. Say that the evidence covers the acceptance criteria only.

A test run is a regression guard. Name the tests that guard the change, but a test result never fills a row.

Put the full transcript in the collapsed block. Past about 60,000 characters it moves to PR comments, one per criterion, and screenshots of a visual surface go in a PR comment from the `evidence` branch (`to-pullrequest` step 11). Paste only the transcripts and output that `to-pullrequest` step 1 ran through `Protect-Evidence.ps1`. The `evidence` branch has the same visibility as the repository, and a pushed commit stays fetchable by its SHA after the branch moves, so nothing unscanned goes there either.

### Merge Danger

Describe whether it's a one-way or two-way door. You can walk back through two-way doors, but not one-way doors. A PR that is cheap to roll back is lower risk. Changes that involve destructive actions or hard-to-reverse decisions are one-way doors.

The blast radius is the potential impact or scope of the changes introduced by this PR. Consider all possibilities. Examples are layout shift, breakages for consumers, mobile responsiveness, etc. When `prove-it` ran, use its safety fact, the consumers it checked and the proof level it reached.

## Credits

Adapted from the `pr` skill in [mattpocock/skills](https://github.com/mattpocock/skills) (MIT), at
commit `6f7f783`. Its Summary visuals and placement guidance come from
[Dex Horthy](https://github.com/dexhorthy)'s
[`show-me`](https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md)
skill (Humanlayer), reproduced almost word for word upstream.
