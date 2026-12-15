---
name: to-pullrequest
description: "Create a pull request on GitHub (`gh pr create`) or Azure DevOps (`az repos pr create`) with a drafted title/body that has been run through the `write` skill first, so AI-sounding prose never ships in a PR description. Use when the user says 'open a PR', 'create a pull request', 'make a PR for this', 'submit this branch for review', or similar phrasing that asks for a brand-new PR to be opened. NOT for reviewing an existing PR (use `pr-review` for someone else's PR, `code-review` for your own), NOT for merging/completing a PR, NOT for editing an already-open PR's description, and NOT for CI/merge-gate checks or review-thread resolution — this skill stops once the PR is created."
metadata:
  author: justin
  version: "1.0.0"
---

# Open a pull request (write-drafted, GitHub or Azure DevOps)

Creates a new pull request on GitHub or Azure DevOps with a title and body that have gone
through the `write` skill before the PR is opened — closing the generation-time gap where
"open a PR" routes straight to a raw CLI call with no prose-quality step. See `GLOSSARY.md`'s
"Generation-time gap" entry for why widening `write`'s own trigger alone doesn't fix this.

## When to use

- The user asks to open/create a pull request, on GitHub or Azure DevOps, for the current
  branch's committed work.
- NOT for reviewing an existing PR (`pr-review` for someone else's PR on GitHub or Azure
  DevOps; `code-review` for your own, which takes a PR target).
- NOT for merging, completing, or setting auto-complete on a PR.
- NOT for editing the description of a PR that already exists.
- NOT for CI/merge-gate readiness or resolving review threads — out of scope, see below.

## Scope boundary

This skill stops the moment the PR is created and its URL is reported back. CI/merge-gate
readiness, review-thread resolution, and auto-complete/merge are explicitly out of scope for
this skill — they belong to a separate skill if one is wanted later.

## Preconditions

- `gh` CLI authenticated (GitHub) or `az` CLI with the azure-devops extension, logged in
  (`az login`) (Azure DevOps).
- A bare-worktree repo layout uses the convention in the project's `AGENTS.md` → "Git
  worktrees" section (in this dotfiles repo that section lives in `ai-agents/AGENTS.md`, the
  file projected as the installed global `AGENTS.md`): branch work happens in its own
  worktree, never in `main`. In a normal (non-worktree) clone, the branch guard below still
  applies — it just means "not the default branch."

## Steps

1. **Evidence guard.** Run this first, before any other step and before any `gh` or `az`
   call, so a branch without real evidence stops in any repo. When the spec has a Scenarios
   line, run the repo's Scenario runner on the head commit for that folder (in this repo,
   `verify.ps1 scenarios -Spec <id>-<slug> -Commit <head>`). Its Evidence rows are the evidence
   for the built criteria; take their base rows from the spec's Baseline. A `judged` criterion
   needs its Evidence row from the acceptance verifier or the user: who judged it, the passages
   read and the verdict. A criterion marked `after merge` or `attended` is exempt: list it as
   pending. When any built criterion has no PASS row on the head, or any criterion has only a
   test result (a test-runner call such as `dotnet test`, `Invoke-Pester`, `npm test`, `pytest`,
   `go test` or `cargo test`) or no evidence, stop and open no PR, with the line
   `STOPPED: no Verification run evidence for <criterion IDs>`. With no spec or acceptance
   criteria, the Evidence section still needs one run of the changed tool through its public
   surface. A change with nothing to run (docs only) says so and names the closest substitute.
   Then save each transcript and key-output excerpt you will post to its own file, with any
   screenshot caption, and run [scripts/Protect-Evidence.ps1](scripts/Protect-Evidence.ps1) on
   them all (`pwsh -NoProfile -File <skill>/scripts/Protect-Evidence.ps1 <files>`). It runs
   gitleaks when it is on PATH and its own rules always, and rewrites each file with every
   match as `[REDACTED:<rule>]`. From here on, post only those files. When it exits non-zero,
   stop and open no PR, with the line `STOPPED: the evidence secret scan failed for <files>`.
   A screenshot cannot be redacted: post none for a criterion whose transcript had a
   redaction, and say so beside its row.

2. **Branch guard.** Determine the current branch (`git branch --show-current` — a bare name,
   e.g. `main`) and the repo's default branch, then **normalize both to a bare branch name
   before comparing** — `git symbolic-ref refs/remotes/origin/HEAD` and `az repos show
   --query defaultBranch` return a ref (`refs/remotes/origin/main` / `refs/heads/main`), and
   `gh repo view --json defaultBranchRef --jq .defaultBranchRef.name` returns a bare name
   directly. Strip any `refs/remotes/origin/` or `refs/heads/` prefix before comparing; a raw
   string compare against the ref form silently never matches and lets the guard pass on
   `main`. If the current branch **is** the default branch, refuse and stop — do not open a PR
   from `main`/`master`/the default branch. Point at `AGENTS.md` → "Git worktrees" for the fix
   (branch into its own worktree) rather than re-explaining the convention here.

3. **Dirty-tree guard.** Run `git status --porcelain`. If it is not clean:
   - Ask whether to stage and commit the outstanding changes, or stop.
   - Never draft a PR body that describes uncommitted changes as if they were already part of
     the branch's history — the body must describe committed commits only.

4. **Gather the diff and commits.** `git log <default-branch>..HEAD` and `git --no-pager diff
   <default-branch>...HEAD` (three-dot, merge-base diff) are the source material for the
   title and body. Do not draft from memory of the conversation alone.

5. **Draft the title.** Conventional Commits format (`feat(scope): summary`, `fix: summary`,
   etc.), consistent with this repo's commit convention (see `ai-agents/AGENTS.md` → "Commits" in
   this repo, or the project's own commit convention elsewhere). If the branch has one commit,
   the title can start from that commit's subject; if several, summarize the net change. A
   commit subject can itself contain quotes, backticks, or `$()` — treat the title with the
   same shell-escaping care as the body (step 10), not as a string safe to interpolate
   unescaped into a `--title "<title>"` argument.

6. **Check for a PR template.**
   - GitHub: look for `.github/PULL_REQUEST_TEMPLATE.md` (or `.github/PULL_REQUEST_TEMPLATE/`
     for multiple templates). If present, fill it in section by section rather than
     overwriting it with a freeform body.
   - Azure DevOps: look for `pull_request_template.md` (or `PULL_REQUEST_TEMPLATE.md`) in the
     repo root, `.azuredevops/`, or `docs/` — ADO checks all three by default — or a path
     configured in project settings if none of those are present. If found, fill it in the
     same way.
   - No template found in either case: draft the body from [BODY-TEMPLATE.md](BODY-TEMPLATE.md).
     It has three sections: a Summary that shows the change with the smallest visual that makes
     it clear (pseudocode, a call tree, a file tree, Mermaid, or a diff sketch), the Evidence
     table of the runner's rows from step 1, with the base rows and the `judged` rows beside it
     and the full transcript in a collapsed block, and a
     Merge Danger call (one-way or two-way door, plus blast radius). In a repo template, put
     the same table and transcript in its testing or evidence section.

7. **Draft the body, then run it through `write`.** Compose the full title + body from steps
   4–6, then invoke the `write` skill on that draft before it goes anywhere near `gh`/`az`.
   This is the step that closes the generation-time gap — do not skip it because the draft
   "looks fine."

8. **Linking — handled per forge, not generically:**
   - **GitHub**: link via body-text keywords only — `Fixes #N` / `Closes #N`. Default to
     same-repository issues (`#N` resolves against the PR's own repo); a cross-repo link
     (`Fixes owner/repo#N`) is possible but only use it when the user explicitly names another
     repository — don't guess at one. Do not use a numeric flag; `gh pr create` has none for
     issue linking.
   - **Azure DevOps**: `--work-items <id>` on `az repos pr create` is documented (`--help`:
     "IDs of the work items to link to the new pull request") but **confirmed unreliable on
     create** — see step 10's ADO subsection. Link with a separate `az repos pr work-item add
     --id <pr-id> --work-items <id>` call after creation instead; verify with `az repos pr
     work-item list --id <pr-id>`. An `AB#123` mention inline in the body is optional/
     supplementary flavor text only — never a substitute for the actual link.

9. **Draft vs ready.** Ask the user whether the PR should be open for review now or a draft,
   unless they already said so. If they don't answer or don't care, default to a **draft**.
   With an `attended` criterion pending, open a draft and name the criterion in the body: merge
   waits on its Evidence row.
   On GitHub, `--draft` on `gh pr create` is reliable. On Azure DevOps, **`--draft true` on
   `az repos pr create` is confirmed unreliable** — see step 10's ADO subsection; set it via a
   follow-up `az repos pr update` and verify.

10. **Write the body to a temp file, never inline.** Save the write-polished body to a temp
   file and pass it by file, not as an inline multi-line string — inline strings break on
   `gh`/`az` shell-escaping (quotes, backticks, `$()`, newlines).
   - GitHub: `gh pr create --title "<title>" --body-file <tmpfile> [--draft]`. Reliable as
     documented — no known gotcha here.
   - **Azure DevOps — confirmed broken on `create`, verified working via `update`+`add`
     (azure-cli 2.89.1, azure-devops extension 1.0.2, tested 2026-08-21):** a single
     `az repos pr create --title ... --description ... --draft true --work-items <id>` call
     silently drops or mis-sets all three of the non-title/branch flags at once — the created
     PR came back with `isDraft: false` despite `--draft true`, `workItemRefs: null` despite
     `--work-items <id>`, and `description` truncated to only its first line despite passing
     the full temp-file content with `-Raw`. The single-string form
     (`Get-Content <tmpfile> -Raw`) is what truncates; do not use `-Raw` for this call. The verified-working sequence is three calls:
     1. `az repos pr create --title "<title>" --source-branch <branch> --target-branch
        <default-branch> --org <org-url> --project "<project>" --repository <repo>`
        (title/branches only — no `--description`, `--draft`, or `--work-items` on this call).
     2. `az repos pr update --id <pr-id> --description (Get-Content <tmpfile>) --draft true
        --org <org-url>` — pass the **line array** (no `-Raw`) here; on `update` this lands
        correctly as a multi-line description (`az`'s own `--help` note, "Each value sent to
        this arg will be a new line," describes `update`'s actual behavior, not `create`'s).
     3. `az repos pr work-item add --id <pr-id> --work-items <id> --org <org-url>`.
     **Verify all three after, every time** — `az repos pr show --id <pr-id> --query
     "{isDraft:isDraft, title:title}"`, then re-read `description` in full (not just its
     length) to confirm it isn't truncated, then `az repos pr work-item list --id <pr-id>`.
     Do not trust the `create`/`update` command's own JSON response as proof; re-fetch.

11. **Post the evidence.** After the PR exists, post only the files that step 1 scanned:
    - Long transcript: when the body with the full transcript would pass about 60,000
      characters (GitHub caps a body or a comment at 65,536), keep the table in the body and
      post the full transcript as PR comments, one per criterion.
    - Screenshots, only for a visual surface (a UI, a rendered page, a terminal UI). GitHub
      has no REST upload for comment images, so commit each PNG to the repo's orphan
      `evidence` branch under `pr-<n>/` with `git push`. Create the branch once, from an
      orphan commit that holds only evidence. Then post a PR comment that links each image as
      `![<criterion>](https://raw.githubusercontent.com/<owner>/<repo>/evidence/pr-<n>/<file>.png)`.
      That raw URL serves the PNG from a public repo; check that a private repo's image
      renders before relying on it. Azure DevOps: upload each image with the Pull Request
      Attachments - Create REST call and link the returned URL inline in a PR comment; on the
      work item, upload it with Attachments - Create and add it as an `AttachedFile` relation
      with Work Items - Update. The Azure DevOps path has not been run yet, so check that the
      image renders on its first use.
    - The spec's issue or work item gets a comment with the evidence table, the key output
      lines and a link to the PR.

12. **Report.** Relay the created PR's URL (and number) back to the user. Stop here — do not
    chain into CI checks, review-thread handling, or merge/auto-complete.

## Gotchas

| What happened | Rule |
|---|---|
| PR opened from `main` because the guard was skipped | Branch guard is step 2, non-negotiable; refuse and point at the `AGENTS.md` worktree convention |
| Body described uncommitted local changes | Dirty-tree guard: stage+commit explicitly first, or stop — never describe an uncommitted diff |
| Body written inline as a `gh pr create --body "..."` heredoc | Always write the body to a temp file: `--body-file` on GitHub; on Azure DevOps, the line-array `az repos pr update --description (Get-Content <tmpfile>)` from step 10. Inline multi-line strings break on shell-escaping |
| GitHub issue linked with a flag that doesn't exist | GitHub linking is body-text keywords only (`Fixes #N`/`Closes #N`), same-repo |
| ADO work item only mentioned as `AB#123` in the text | That's supplementary only; the real link is `az repos pr work-item add` after creation (step 8) |
| PR opened straight to ready-for-review without asking | Draft-vs-ready is an explicit step; default to `--draft` when unspecified |
| A Verification run printed a token, and the transcript went into the PR | Step 1 runs `scripts/Protect-Evidence.ps1` on every transcript, excerpt and caption before anything is posted; a body or comment keeps its edit history and a pushed `evidence` commit stays fetchable by its SHA, so redact before, never after |
| PR opened with only "tests pass" as evidence | The evidence guard is step 1: a test-runner call is a regression guard, never a Verification run; stop before any `gh` or `az` call |
| Body drafted and sent to `gh`/`az` without going through `write` | Step 7 is the point of this skill; never skip it |
| `az repos pr create --description ... --draft true --work-items <id>` in one call came back `isDraft: false`, `workItemRefs: null`, description truncated to one line | Confirmed broken on `create` (azure-cli 2.89.1 / azure-devops ext 1.0.2). Create with title/branches only, then `az repos pr update --id <id> --description (Get-Content <tmpfile>) --draft true` (line array, no `-Raw`), then `az repos pr work-item add --id <id> --work-items <id>` — see step 10's ADO subsection. Always re-fetch and verify, don't trust the command's own response. |

## Related

- `write` — the prose-quality pass this skill routes every drafted title/body through (step 7).
- [BODY-TEMPLATE.md](BODY-TEMPLATE.md) — the default body when the repository has no PR template, adapted from mattpocock/skills' `pr`.
- `pr-review` — reviews an *existing* PR; this skill only creates new ones.
- `AGENTS.md` → "Git worktrees" — the branch-guard convention referenced in step 2.
