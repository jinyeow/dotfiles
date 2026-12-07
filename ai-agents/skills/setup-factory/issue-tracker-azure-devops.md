# Issue tracker: Azure DevOps Boards

Issues and specs for this repo live as work items in Azure DevOps Boards. Use the `az boards` commands of the Azure CLI's `azure-devops` extension. When an Azure DevOps MCP server is connected, you may use its tools for the same operations instead.

## Project

- Organization: `https://dev.azure.com/<org>/`
- Project: `<project>`
- Work-item type for an issue, spec or ticket: `Product Backlog Item`
- Closed state: `Done`

The type and the closed state depend on the project's process (**Project settings** > **Process** shows it):

| Process | Work-item type | Closed state |
| ------- | -------------- | ------------ |
| Scrum   | Product Backlog Item | Done   |
| Agile   | User Story     | Closed       |
| Basic   | Issue          | Done         |
| CMMI    | Requirement    | Closed       |

An inherited process can rename types and states. Record the names this project uses.

Below, `<org>`, `<project>`, `<item-type>` and `<closed>` stand for the four values above.

## Rules for every call

- Pass `--organization <org>` on every call, and also `--project <project>` on `az boards query` and `az boards work-item create`.
- The description and discussion fields hold HTML. Before you write markdown to them, escape `&`, `<` and `>` first. Then wrap paragraphs in `<p>`, headings in `<h2>` or `<h3>`, list items in `<ul><li>`, and code blocks in `<pre><code>`. When you read them, strip the tags.
- `az boards query` runs flat WIQL only (`FROM WorkItems`), so it cannot follow links. To find children, query `[System.Parent] = <id>`.
- `System.Parent` is read-only. Set a parent with a relation (see **Make a work item a child of a parent**).
- Tags are one semicolon-separated field, `System.Tags`. `az boards work-item update --fields "System.Tags=..."` adds the tags you give to the ones already there, and never removes one. To remove a tag, replace the whole list through the REST API (see **Apply / remove labels**).

## Conventions

- **Create a work item**: `az boards work-item create --organization <org> --project <project> --type "<item-type>" --title "..." --description "<html>"`. The new work item's number is the `id` in the output.
- **Read a work item**: `az boards work-item show --organization <org> --id <n>`. The title, description, state and tags are under `fields`. For the comments: `az rest --method get --resource 499b84ac-1321-427f-aa17-267ca6975798 --url "<org><project>/_apis/wit/workItems/<n>/comments?api-version=7.1-preview.3"`, with spaces in the project name written as `%20`.
- **List work items**: `az boards query --organization <org> --project <project> --wiql "SELECT [System.Id], [System.Title], [System.State], [System.Tags] FROM WorkItems WHERE [System.TeamProject] = '<project>' AND [System.WorkItemType] = '<item-type>' AND [System.State] NOT IN ('<closed>', 'Removed') AND [System.Tags] CONTAINS '<tag>' ORDER BY [System.Id]"`. Drop or change the tag clause as needed.
- **Make a work item a child of a parent**: `az boards work-item relation add --organization <org> --id <child> --relation-type parent --target-id <parent>`.
- **Blocking**: a predecessor link. `az boards work-item relation add --organization <org> --id <blocked> --relation-type predecessor --target-id <blocker>`. A work item is unblocked when each of its predecessors is in `<closed>` or `Removed`.
- **Count open blockers**: `az boards work-item relation show --organization <org> --id <n>` lists the relations with their names. Read each `Predecessor` with **Read a work item** and count those still open.
- **Comment on a work item**: `az boards work-item update --organization <org> --id <n> --discussion "<html>"`.
- **Apply / remove labels**: labels are tags.
  - Apply: `az boards work-item update --organization <org> --id <n> --fields "System.Tags=<tag>"`.
  - Remove: read `System.Tags` and drop the tag. Write the remaining list (empty to clear every tag) to a file, `patch.json`: `[{"op": "replace", "path": "/fields/System.Tags", "value": "<tag>; <tag>"}]`. Then run `az rest --method patch --resource 499b84ac-1321-427f-aa17-267ca6975798 --headers "Content-Type=application/json-patch+json" --url "<org>_apis/wit/workitems/<n>?api-version=7.1" --body @patch.json`.
- **Edit the body**: read the description, edit it, then `az boards work-item update --organization <org> --id <n> --description "<html>"`.
- **Close**: `az boards work-item update --organization <org> --id <n> --state "<closed>" --discussion "<html explanation>"`.

## Signing in with a personal Microsoft account

If `az boards` returns `TF400813: The user '<id>' is not authorized to access this resource` for a member of the organization, check the sign-in. The `azure-devops` extension (seen at 1.0.12) sends `X-VSS-ForceMsaPassThrough: true` on every request. With an `az login` as a personal Microsoft account in an organization backed by Microsoft Entra ID, Azure DevOps then resolves the user as an account outside the organization. `az rest` calls do not send the header, and they work with the same sign-in. Sign in with a work or school account, or try a personal access token (`az devops login --organization <org>`), which has not been tested for this case. To confirm the cause and patch a local copy of the extension, see `docs/azure-devops-cli-msa-sign-in.md` in the dotfiles repo.

## Pull requests

Link a pull request to its work item as the `to-pullrequest` skill says. The work item closes when the pull request completes with **Complete linked work items after merging** selected (`az repos pr update --transition-work-items true`). Otherwise, close it as in **Close**.

**PRs as a request surface: no.** _(This template does not support external pull requests in the triage queue.)_

## When a skill says "publish to the issue tracker"

Create a work item of type `<item-type>`.

## When a skill says "fetch the relevant ticket"

Read it as in **Read a work item** above, comments included.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single work item with **child** work items as tickets.

- **Map**: a work item tagged `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body in its description.
- **Child ticket**: a work item that is a child of the map (see **Make a work item a child of a parent**), tagged `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: see **Blocking** under Conventions.
- **Frontier query**: `az boards query --organization <org> --project <project> --wiql "SELECT [System.Id], [System.Title], [System.Tags] FROM WorkItems WHERE [System.Parent] = <map> AND [System.State] NOT IN ('<closed>', 'Removed') AND [System.AssignedTo] = '' ORDER BY [System.Id]"`, then drop any with an open blocker (see **Count open blockers**). The lowest number wins.
- **Claim**: `az boards work-item update --organization <org> --id <n> --assigned-to "<your sign-in name>"`, the session's first write. `az account show --query user.name -o tsv` prints the sign-in name.
- **Resolve**: comment with the answer, close the ticket (see **Close**), then append a context pointer (gist + link) to the map's Decisions-so-far (see **Edit the body**).
