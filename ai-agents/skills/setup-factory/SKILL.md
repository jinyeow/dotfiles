---
name: setup-factory
description: "Configure this repo for the software factory and the engineering skills: set up its issue tracker, its triage and approval labels, and its domain doc layout. Run once in a repo before its first spec."
disable-model-invocation: true
---

# Set up a repo for the software factory

Scaffold the per-repo configuration that the factory chain (`/requirements-gathering` → `/formalize-spec` → `/to-change-plan` → `/critique-spec` → `/implement`, described in `docs/agents/software-factory.md` of the dotfiles repo) and the other engineering skills assume:

- **Issue tracker**: where issues and specs live (GitHub by default; GitLab, Azure DevOps Boards and local markdown are also supported out of the box)
- **Labels**: the strings used for the five canonical triage roles, one of which, `ready-for-agent`, is the spec approval that `/critique-spec` adds on the user's yes
- **Domain docs**: where `GLOSSARY.md` and ADRs live, and the consumer rules for reading them

This is a prompt-driven skill, not a deterministic script. Explore, present what you found, confirm with the user, then write.

## Process

### 1. Explore

Look at the current repo to understand its starting state. Read whatever exists; don't assume:

- `git remote -v` and `.git/config`: is this a GitHub, GitLab or Azure DevOps repo? Which one?
- `AGENTS.md` and `CLAUDE.md` at the repo root: does either exist? Is there already an `## Agent skills` section in either?
- `GLOSSARY.md` and `GLOSSARY-MAP.md` at the repo root, and the legacy `CONTEXT.md` / `CONTEXT-MAP.md`. If a legacy file exists, offer to `git mv` it to its `GLOSSARY` name and rewrite those names in `docs/agents/domain.md`.
- `docs/adr/` and any `src/*/docs/adr/` directories
- `docs/agents/`: does this skill's prior output already exist?
- `.scratch/`: a sign that a local-markdown issue tracker convention is already in use
- A verification skill (`.agents/skills/verify-*/` or `.claude/skills/verify-*/`): does it have a Scenario runner that meets the contract in Section D?
- Monorepo signals: a `pnpm-workspace.yaml`, a `workspaces` field in `package.json`, or a populated `packages/*` with its own `src/`. These are present only in a genuinely large multi-package repo; their absence means single-context, which is almost every repo.

### 2. Present findings and ask

Summarise what's present and what's missing. Then take the sections in order. One section, one answer, then the next.

Lead each section with the recommended answer so the user can accept it in a word. Give a one-line explainer only when the choice genuinely branches; skip the section entirely when exploration already settled it (Section C when there's no monorepo).

**Section A: Issue tracker.**

> Explainer: The "issue tracker" is where issues live for this repo. Skills like `to-change-plan`, `triage`, and `formalize-spec` read from and write to it. They need to know whether to call `gh issue create`, write a markdown file under `.scratch/`, or follow some other workflow you describe. Pick the place you actually track work for this repo.

Default posture: these skills were designed for GitHub. If a `git remote` points at GitHub, propose that. If a `git remote` points at GitLab (`gitlab.com` or a self-hosted host), propose GitLab. If a `git remote` points at Azure DevOps (`dev.azure.com`, `ssh.dev.azure.com` or `<org>.visualstudio.com`), propose Azure DevOps Boards. Otherwise (or if the user prefers), offer:

- **GitHub**: issues live in the repo's GitHub Issues (uses the `gh` CLI)
- **GitLab**: issues live in the repo's GitLab Issues (uses the [`glab`](https://gitlab.com/gitlab-org/cli) CLI)
- **Azure DevOps Boards**: issues live as work items in the project's Azure Boards (uses the `az boards` commands of the Azure CLI's `azure-devops` extension)
- **Local markdown**: issues live as files under `.scratch/<feature>/` in this repo (good for solo projects or repos without a remote)
- **Other** (Jira, Linear, etc.): ask the user to describe the workflow in one paragraph; the skill will record it as freeform prose

Record the choice in `docs/agents/issue-tracker.md`. The GitHub and GitLab templates carry a "PRs as a request surface" flag, defaulted **off**. Leave it off and don't raise it: a user who wants external PRs in the triage queue can flip the flag in the file later.

A GitHub or GitLab tracker needs a reachable repo. When the user picks one and no `git remote` points at that host, get the repo URL from them and wire it up (`git init` if needed, `git remote add origin <url>`) before going further. Done when `gh repo view` / `glab repo view` prints the project from inside this directory; if it can't, stop and tell the user what's missing.

An Azure DevOps Boards tracker needs the organization, the project and the process. Read the organization and project from the remote: `https://dev.azure.com/<org>/<project>/_git/<repo>`, `git@ssh.dev.azure.com:v3/<org>/<project>/<repo>` or `https://<org>.visualstudio.com/<project>/_git/<repo>`. Record the organization as `https://dev.azure.com/<org>/`, and decode `%20` in the project name to a space. Ask the user for the project's process and fill in the work-item type and the closed state from the template's table. Then run, from inside this directory:

```
az boards query --organization <org> --project <project> --wiql "SELECT [System.Id] FROM WorkItems WHERE [System.TeamProject] = '<project>'"
```

Done when it exits 0. If it fails, stop and tell the user what's missing: the Azure CLI, its `azure-devops` extension (`az extension add --name azure-devops`), a sign-in (`az login`), or access to the project. A `TF400813` error for a member of the organization usually means a personal Microsoft account sign-in; the template's "Signing in with a personal Microsoft account" section explains it.

**Section B: Label vocabulary.** Always run it: the spec chain needs the approval label even in a repo that never uses `/triage`. `/formalize-spec` publishes a spec with no label, `/critique-spec` adds `ready-for-agent` when the user approves it, and `/formalize-spec` removes it when a spec is amended. Ask exactly one question:

> Do you want to keep the default labels? (recommended: **yes**)

The defaults are the five canonical roles, each label string equal to its name: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. On **yes**, write them as-is. Only if the user says no, usually because their tracker already uses other names (e.g. `bug:triage` for `needs-triage`), collect the overrides so the skills apply existing labels instead of creating duplicates.

**Section C: Domain docs.** Default to **single-context** (one `GLOSSARY.md` + `docs/adr/` at the repo root). This fits almost every repo; write it without asking.

Offer **multi-context** (a root `GLOSSARY-MAP.md` pointing to per-context `GLOSSARY.md` files) only when exploration found monorepo signals. Then confirm which layout they want.

**Section D: Verification.** Ask nothing. Each acceptance criterion needs a Verification run: the artifact as it ships, driven through its public surface in a scenario of the repo's verification skill (`docs/adr/verification-means-a-real-run.md` in the dotfiles repo). Each built criterion has a scenario script, `AC<n>-<slug>.ps1` in the skill's `scenarios/<id>-<slug>/` folder with `frozen.sha256`: its first line is `# Base: red "<regex>"` or `# Base: same`, it takes `-Repo <checkout>` and `-Out <folder>`, and it ends with a `PASS:` or `FAIL:` line. The repo needs a Scenario runner: a command that takes the spec folder and a commit, refuses a scenario that no longer matches `frozen.sha256`, runs each scenario against a detached worktree of the commit with its own HOME and temp folder, and prints one Evidence row per scenario, `| <scenario> | <commit> | <exit code> | <key output> | <PASS, RED or FAIL> |`, exiting 0 only when every row is PASS. When the verification skill has one, record it. When it has none, scaffold it in the verification skill on that contract (the dotfiles repo's `verify.ps1 scenarios` is one), show it to the user with the rest of the draft, and record it.

### 3. Confirm and edit

Show the user a draft of:

- The `## Agent skills` block to add to whichever of `CLAUDE.md` / `AGENTS.md` is being edited (see step 4 for selection rules)
- The contents of `docs/agents/issue-tracker.md`, `docs/agents/triage-labels.md`, and `docs/agents/domain.md`

Let them edit before writing.

### 4. Write

**Pick the file to edit:**

- If `AGENTS.md` exists, edit it.
- Else if `CLAUDE.md` exists, edit it.
- If neither exists, ask the user which one to create; don't pick for them.

Never create `AGENTS.md` when `CLAUDE.md` already exists (or vice versa); always edit the one that's already there.

If an `## Agent skills` block already exists in the chosen file, update its contents in-place rather than appending a duplicate. Don't overwrite user edits to the surrounding sections.

The block:

```markdown
## Agent skills

### Issue tracker

[one-line summary of where issues are tracked]. See `docs/agents/issue-tracker.md`.

### Triage labels

[one-line summary of the label vocabulary]. See `docs/agents/triage-labels.md`.

### Domain docs

[one-line summary of layout: "single-context" or "multi-context"]. See `docs/agents/domain.md`.

### Verification

[the verification skill's Scenario runner, such as `verify.ps1 scenarios -Spec <id>-<slug> -Commit <sha>`]. Each built criterion's Verification run is its frozen scenario script, and the runner's Evidence rows are the evidence.
```

On GitHub or GitLab, create each configured label the tracker lacks (`gh label create` / `glab label create`). On Azure DevOps Boards the labels are work-item tags, and a tag exists once a skill first writes it, so there is nothing to create. For a local-markdown or other tracker, the labels are the strings the skills write into the issue, so there is nothing to create.

Then write the docs files using the seed templates in this skill folder as a starting point:

- [issue-tracker-github.md](./issue-tracker-github.md): GitHub issue tracker
- [issue-tracker-gitlab.md](./issue-tracker-gitlab.md): GitLab issue tracker
- [issue-tracker-azure-devops.md](./issue-tracker-azure-devops.md): Azure DevOps Boards issue tracker
- [issue-tracker-local.md](./issue-tracker-local.md): local-markdown issue tracker
- [triage-labels.md](./triage-labels.md): label mapping
- [domain.md](./domain.md): domain doc consumer rules + layout

For "other" issue trackers, write `docs/agents/issue-tracker.md` from scratch using the user's description.

### 5. Done

Tell the user the setup is complete, which skills will now read from these files, and that the next step for a new piece of work is `/requirements-gathering`. Mention they can edit `docs/agents/*.md` directly later; re-running this skill is only necessary if they want to switch issue trackers or restart from scratch.
