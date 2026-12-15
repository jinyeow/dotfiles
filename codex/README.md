# codex

Config for [OpenAI Codex CLI](https://developers.openai.com/codex), wired up as a
read-only second-opinion reviewer for Claude Code.

## How it fits with Claude Code

Claude Code is the primary driver. It asks Codex for a cross-model review on demand by calling
`codex exec` read-only: `code-review` offers it as a second opinion when `codex` is on `PATH`
(see the "Second opinion: Claude Code mechanics" section in `claude/CLAUDE.md`). The
integration is one-way: Claude → Codex. Codex 0.174.0 has no MCP server mode, so nothing is
registered in Claude Code; setup removes the `codex` MCP entry that earlier setups added. From
Pi, `code-review`'s second-opinion step uses the same CLI call, and skips the step when it finds
no reviewer.

Two permission postures, one config file:

| Path | Posture | Where set |
|---|---|---|
| **Reviewer** (Claude calls Codex) | read-only, non-interactive, medium effort | flags on each call: `codex exec --sandbox read-only -c approval_policy=never -c model_reasoning_effort=medium` (`ai-agents/skills/_shared/reviewer-models.md`) |
| **Standalone** (you run `codex`) | workspace-write, asks first | `config.toml` (`approval_policy = "on-request"`, `sandbox_mode = "workspace-write"`, and on Windows `[windows] sandbox = "elevated"`) |

## Shared conventions (single source)

Your personal coding conventions live in **`ai-agents/AGENTS.md`**, not here. Both tools
read the same content:

- Claude Code: `~/.claude/CLAUDE.md` imports it via `@~/.claude/AGENTS.md`.
- Codex: it is installed to `~/.codex/AGENTS.md`, which Codex reads for every project.

So `setup.ps1 -Module codex` copies `ai-agents/AGENTS.md` → `~/.codex/AGENTS.md`. Edit the
conventions in `ai-agents/AGENTS.md` only; re-run the installer to push the copy.

## Files

| File / Directory | Installed to | Notes |
|---|---|---|
| `config.toml` | `~/.codex/config.toml` | Model + standalone permissions; also registers the `bicep` MCP server (`[mcp_servers.bicep]`) and the read-only `azure` MCP server (`[mcp_servers.azure]`, the `azmcp` tool that `setup.ps1 -Module azuremcp` installs); scope and rationale are in the file's comments |
| `../ai-agents/AGENTS.md` (shared) | `~/.codex/AGENTS.md` | Personal conventions (sourced from the ai-agents module) |
| `../ai-agents/AGENTS.d/` (shared) | `~/.codex/AGENTS.d/` | Progressive-disclosure satellite files `AGENTS.md` links out to on demand (sourced from the ai-agents module) |
| `block-dangerous-git.sh` | `~/.codex/block-dangerous-git.sh` | `PreToolUse` hook that denies dangerous git commands — see "Git guardrails" below. Copied by both installers |
| `ai-reference-guard.sh` | `~/.codex/ai-reference-guard.sh` | `PreToolUse` hook that hard-blocks AI/Claude/Codex/Copilot/co-authored-by references from landing in a commit, PR, or Azure Boards item — see "AI-reference hard-block" below. Copied by both installers |
| `../ai-agents/_shared/banned-ai-terms.txt` (shared) | `~/.codex/banned-ai-terms.txt` | Wordlist `ai-reference-guard.sh` reads as a sibling file — shared with the same hook's Claude Code and Pi ports (issue #219) |
| `../ai-agents/_shared/destructive-git-rules.json` (shared) | `~/.codex/destructive-git-rules.json` | Rules `block-dangerous-git.sh` reads as a sibling file, shared with the Claude Code and Pi guards. Copied by both installers |
| `hooks.json` | merged into `~/.codex/hooks.json` | Tracked `hooks.PreToolUse` (two entries: `block-dangerous-git.sh`, `ai-reference-guard.sh`) + `hooks.SessionStart` fragment; the installer merges all three, preserving any pre-existing foreign entry or hook in either event key (e.g. herdr's own `SessionStart` entry). Merged by both installers; `setup.sh` needs `jq` for the merge |
| `ai-agents/skills/<name>/` (portable) | `~/.codex/skills/<name>/` | Portable global skills |
| `codex/skills/<name>/` | `~/.codex/skills/<name>/` | Codex-native skills (win on name collision) |
| `templates/work-AGENTS.md` | — (manual copy) | Drop into an Azure work repo root as `AGENTS.md` |

`config.toml` and the shared `AGENTS.md` are **copied** on both platforms (like the claude
module), so the live `~/.codex` copies can drift — re-run the installer (`setup.ps1 -Module
codex` or `./setup.sh -m codex`) to push repo → live.

## Git guardrails

`setup.ps1 -Module codex` installs a `PreToolUse` hook (matcher `Bash`) that blocks the same
destructive git commands: `git push` (all variants), `git reset --hard`, `git clean -f`/`-fd`,
`git branch -D`, and `git checkout .` / `git restore .`. The rules come from
`ai-agents/_shared/destructive-git-rules.json`, which the Claude and Pi guards also read.
`setup.ps1` copies it to `~/.codex/destructive-git-rules.json` beside the hook. A missing or
invalid rules file blocks every git command. It also blocks a commit on the repo's default branch
(`origin/HEAD`, checked in the payload's `cwd`), unless `git config agent.allowDefaultBranch true`
is set in that repo, and blocks an agent setting that key. Before matching it scrubs shell
syntax (quotes, comments, escapes, substitutions, `bash -c`/`eval`/`ssh` arguments) the same way
as the Claude and Pi guards, as the rules file's `_comment` describes. See
`codex/block-dangerous-git.sh`'s own comments for its command extraction (the
`python3`/`python` command-extraction tier now checks the pipeline actually succeeds, not just
that an executable exists on PATH — a bare `command -v python3` check is also true for
Windows's WindowsApps "app execution alias" stub, which exists on PATH but fails when run,
which would otherwise leave every command silently unmatched and disable the guardrail). After
the python tiers it parses the payload with perl's `JSON::PP`; when no parser works, a payload
that mentions git is blocked.

Blocked via the standard Codex hook contract: exit 2 with a reason on stderr. Registered
user-scope (`~/.codex/hooks.json`), matching this repo's own Claude Code guardrail scope
choice (`~/.claude/settings.json`). Because `~/.codex/hooks.json` may already carry herdr's own
`SessionStart` entry, the installer merges `hooks.PreToolUse` and `hooks.SessionStart` rather
than overwriting the file — `PreToolUse` filters out a whole foreign entry if any hook inside it
matches either of the two guardrail scripts (each merged in its own independent pass, keyed by
the script's own filename, so one guardrail's install problem can't silently break the other's
entry — see the "AI-reference hard-block" section below), while `SessionStart` filters at the
individual-hook level so a foreign hook sharing an entry with a stale project-brain hook is
kept — see `Install-Codex` in `setup.ps1`.

Both installers copy the hook and merge `hooks.json`. The tracked `codex/hooks.json` fragment's
hook command is `bash ~/.codex/block-dangerous-git.sh`. Codex CLI executes command hooks with no
shell field, so the `~` would not expand: `setup.sh` (`merge_codex_hooks`) rewrites each merged
command to `bash "<absolute path>"`, filters per hook like `setup.ps1`, and needs `jq`; without
`jq` it warns and skips the merge. On
Windows a bare `bash` resolves through normal PATH search — on a machine with WSL installed
(the common case), that hits `C:\Windows\System32\bash.exe`, the WSL launcher, where the
guardrail script does not exist, silently disabling the hook. On Windows the installer instead
rewrites the merged entry's command to a resolved absolute Git-for-Windows `bash.exe` and the
absolute installed script path (`Resolve-CodexGuardrailBash` in `setup.ps1`); if no real
Git-for-Windows bash can be found, it warns and skips the merge entirely rather than writing a
broken entry.

**Hook trust gate**: per the official hooks docs (`developers.openai.com/codex/hooks`), a
non-managed command hook needs to be reviewed and trusted before Codex will run it — use the
in-session `/hooks` command to inspect and trust a newly registered or changed hook (trust is
keyed to the hook definition's hash, so an edit requires re-trusting). On a fresh machine,
expect Codex to prompt for this the first time a `Bash` tool call reaches the guardrail after
`setup.ps1 -Module codex` has run. `--dangerously-bypass-hook-trust` skips the trust check for
one invocation — intended for automation that already vets its hook sources outside Codex, not
for routine interactive use.

## AI-reference hard-block

`setup.ps1 -Module codex` also installs a second `PreToolUse` hook (matcher `Bash`,
`ai-reference-guard.sh`) that hard-blocks AI/Claude/Codex/Copilot/co-authored-by references
from being written into a `git commit`, a PR (`gh pr create`/`edit`, `az repos pr
create`/`update`), or an Azure Boards item (`az boards ...`, `az devops invoke`) — replacing a
prompt-level "don't reference AI tools" rule that already failed once (issue #219). It also
denies `git commit`/`git push` using `--no-verify`, or `-n` clustered anywhere in a short-flag
token (e.g. `-nm`, valid git for `--no-verify -m`) on commit, outright — since that flag
bypasses this repo's global `commit-msg`/`pre-commit` git hooks (see `git/README.md`) that
carry the same scan — and denies an exported `SKIP_AI_REFERENCE_SCAN`/`SKIP_GITLEAKS=1`
bypassing those same hooks the same way.

Scoped to work repos only, mirroring `git/README.md`'s `commit-msg` scoping:
`git config --type=bool --get work.aiReferenceScan` must print `true`. `git/gitconfig-work` sets
that key for the repos that get the work identity. If the key is unset or false, the hook allows
everything. The check runs against the actual target repo of the command's `git commit`/`git push` when it
carries `-C <path>`, `--git-dir` or `--work-tree` (quoted or bare; all passed on in their
original order, as git applies them), not just the hook's inherited cwd; `cd <path> && git ...` shell-state
tracking remains a known, accepted limitation.

Ported in structure from `block-dangerous-git.sh` (same stdin JSON extraction tiers, same
`BLOCKED:`/`Reason:` stderr format); the wordlist scan itself is new. Reads
`ai-agents/_shared/banned-ai-terms.txt` (one case-insensitive extended regex per line,
`#`-comments and blank lines ignored; `!` lines are exempt names such as `CLAUDE.md` and
`.claude`, deleted from the message values before the match) as a sibling file next to itself at
`~/.codex/banned-ai-terms.txt` — copied alongside the script by `setup.ps1 -Module codex`, not
hardcoded. Fails **closed** (exit 2) only when that wordlist file is missing or unreadable;
fails open for every other non-match condition, matching `block-dangerous-git.sh`'s own
posture. If the wordlist source is missing from the repo at install time, the installer skips
merging this hook's entry entirely (warns instead) rather than installing a broken guardrail
that would fail closed on every Codex `Bash` call — see `Install-Codex` in `setup.ps1`.

Mere prose mentioning a banned term in an unrelated command passes through silently — this is
not a blanket "any command mentioning Claude" denier, only these guarded command shapes gated
on an actual wordlist match.

## Project-brain SessionStart hook

`setup.ps1 -Module codex` registers a `SessionStart` hook that reuses the same
`ai-agents/skills/project-brain/scripts/session-start.ps1` resolver Claude Code's own
`SessionStart` hook runs (see `claude/settings.json`), projected to
`~/.codex/skills/project-brain/scripts/session-start.ps1` like any other portable skill. On
session init/resume/clear, it reads the hook's stdin `cwd`, resolves it to an active initiative
(in-repo `.claude/brain/core.md` first, else `~/.claude/project-brain/brains.json` +
registry.json), and injects that initiative's `core.md` + `STATUS.md` via
`hookSpecificOutput.additionalContext`. It fails safe — any error or no match exits 0 with no
output, never blocking a session.

Because command hooks run with no shell field (same reasoning as the git-guardrail bash
rewrite above), the tracked `~/...` placeholder in `codex/hooks.json` is rewritten to the
resolved absolute installed script path at merge time.

Check `core.md` + `STATUS.md` size for a given initiative against the roughly 2,500-token
`additionalContext` budget the Codex hook-output docs note — this repo does not solve
token-budgeting for oversized initiatives; keep those files lean. Measured against this
repo's own dotfiles brain (`E:\Personal Projects\gateroom\brain\initiatives\dotfiles\`), the combined
`core.md` + `STATUS.md` payload is ~55.6K characters (~13.9K tokens at a 4-chars/token
estimate) — well over budget; expect Codex to truncate or drop the excess for initiatives
this large.

**Cosmetic caveat**: due to an upstream bug (`openai/codex#16933`), injected
`additionalContext` currently renders visibly in the Codex transcript instead of staying
hidden. For project-brain context that visibility is arguably a feature, not a problem — no
workaround is applied here.

## Platform support

Linux/WSL parity is provided by `setup.sh -m codex`: it installs the Codex CLI via OpenAI's
native installer, copies `config.toml`, `AGENTS.md` and the `AGENTS.d/` files into `~/.codex/`, projects skills into
`~/.codex/skills/`, copies the git guardrail and AI-reference hooks with their data files,
merges `hooks.json` (needs `jq`), and registers the MCP reviewer. It adds the project-brain
`SessionStart` hook only when `pwsh` is installed, since that hook runs a PowerShell script. One caveat: the `bicep` MCP server in `config.toml` needs `dnx`
from a .NET 10 SDK, which neither installer provisions on Linux — without it the server fails
at session start and Codex degrades to a session without Bicep tools (the entry is not
`required`, so startup itself is unaffected).

## Fail-closed install gating

If the native installer fails and `codex` is still not on PATH afterward, setup stops before
touching any Codex configuration or resources — no `config.toml`/`AGENTS.md` copy, no MCP
registration, no skills placed — and prints an actionable diagnostic (what failed, and the
manual install/re-run command). A successful install continues through configuration and
projection as normal. This mirrors the Claude CLI bootstrap gating (see `claude/README.md`).

## Manual login boundary

Setup never runs `codex login` — it only installs the CLI and projects configuration. Running
`codex login` (interactive ChatGPT-account OAuth) remains a manual, one-time step you run
yourself, on both platforms.

## Skills

Codex reads the same `SKILL.md` format Claude does (optionally with an `agents/openai.yaml`
per skill), so the installer projects skills into `~/.codex/skills/` from two sources:

1. **`ai-agents/skills/` (portable)** — every portable skill is runtime-neutral and is
   projected to Codex.
2. **`codex/skills/` (Codex-native)** — on Linux, on a name collision the Codex-native skill
   wins; the shared one is filtered out up front. On Windows, hearth places both folders into
   `~/.codex/skills/` and rejects two placements of one file, so `tests/hearth-manifest.Tests.ps1`
   fails until the collision is resolved in `hearth.jsonc`.

Claude-native skills and Claude support content under `claude/skills/` are never projected to Codex.

The shared `council` skill and the review and fix skills (`code-review`,
`refine-until-ready`, `fix-findings`) are available after setup. They are prompt
orchestration contracts, not installed custom agents: the host must use a Codex version
whose native delegation can isolate at least two workers, or report
`unsupported-capability`. Quick mode is the default; debate and external Codex are opt-in.
On a Codex host, `--codex` is rejected unless a separately configured adapter supplies a
genuinely independent provider/context. The findings store is `~/.codex/findings-store/`,
outside the workspace root, which `workspace-write` keeps read-only. `config.toml` lists the
store in `[sandbox_workspace_write] writable_roots`, and setup creates the folder, because the
sandbox does not create a missing writable root. The store cannot move into the workspace:
Codex keeps `.agents/`, `.codex/` and `.git/` there read-only. In the Linux sandbox of
`codex-cli 0.174.0` (`codex sandbox -c sandbox_mode="workspace-write"` with this config), a
write to the store succeeds, and writes to the rest of `~/.codex/` and to `.agents/` fail. On
Windows, `codex exec -s workspace-write` stayed read-only (upstream
[openai/codex#34961](https://github.com/openai/codex/issues/34961)), and this setup is not yet
tested there. A live run on Linux (`evals/afk/results/2026-12-05-phase8-codex/`) showed
`code-review` on Codex writing the store, and `fix-findings` in Claude fixing from it. While
Claude Code is the main harness, Codex only reviews and hands over findings. The `fixer` role
below is for running Codex as the main harness. Its sandbox keeps `.git` read-only, so a Codex
fix or commit needs approval.

**Confirmed minimum version and invocation syntax** (smoke-tested 2026-08-12, closing the
open item previously here): `codex-cli 0.147.0` is confirmed working — `codex features
list` shows `multi_agent` as `stable`/enabled by default on this install. No earlier version
was tested, so 0.147.0 is the asserted floor, not a verified lower bound. Dispatch is the
native `multi_agent` tool surface (`spawn_agent`/`wait`/`send_message`), not a CLI flag or
subcommand; a real end-to-end run from a non-interactive session:

```
codex exec -s read-only -c approval_policy=never --json \
  "Spawn two parallel subagents: one reads correctness.py and reports one line on \
   correctness, one reads conventions.py and reports one line on naming conventions. \
   Wait for both, then summarize both findings in your final response, each line \
   prefixed with the filename."
```

The `--json` event stream showed both children resolve as `collab_tool_call` (`tool:
"wait"`) items, then a single primary-thread `agent_message` with both files' correct,
labelled summaries — no child output reached the transcript directly, confirming the
primary thread is the sole writer of its own final response. This smoke test spawned
anonymous generic subagents only, not the named `[agents.<name>]` roles below, so it
proves the `spawn_agent`/`wait` dispatch primitive, not per-role behavior.

The review skills' custom agents are two `[agents.<name>]` tables in `config.toml`:
`reviewer` (read-only, used for every `code-review` lens and its validation pass) and `fixer`
(workspace-write, used by `fix-findings`). Each resolves by table name as `spawn_agent`'s
`agent_type`. At codex-cli 0.174.0, as at 0.147.0, codex-rs's `config.schema.json` defines
`AgentRoleToml` with `additionalProperties: false`, limited to `config_file`, `description`
and `nickname_candidates` (the same three fields as `agent_roles.rs`'s `AgentRoleConfig`).
Other keys such as `sandbox_mode`, `developer_instructions` and `mcp_servers` parse without
error but are silently dropped, so `description` is the only working per-role channel. Real
enforcement is the orchestrating session's own top-level `sandbox_mode`, which may itself be
`workspace-write`; then nothing enforces a reviewer's read-only posture. A live test confirmed
that a table passed with `-c` resolves as `agent_type` in `codex exec`, while a TOML file
dropped under `<CODEX_HOME>/agents/` did not surface in `codex debug prompt-input`. Not
exercised by this smoke test: the review skills' complete pipelines end-to-end, named custom
roles, or per-role sandbox enforcement. Only the underlying anonymous-subagent dispatch
primitive is proven.

Codex's own built-in skills live alongside at `~/.codex/skills/.system/` and are never
touched by this installer. Claude-specific frontmatter fields (e.g. `disable-model-invocation`)
are ignored by Codex — the per-skill equivalent is a sibling `agents/openai.yaml` with
`policy: { allow_implicit_invocation: false }` (see `refactor-agents-md` for an example).

"Agent" means two distinct things in Codex's vocabulary. Per-skill identity is an
`agents/openai.yaml` file nested inside a skill folder — no separate install step needed, it
is placed with its skill. Separately, `multi_agent` dispatch roles (the read-only
reviewer and workspace-write fixer used by the review skills above) are `[agents.<name>]`
tables in `config.toml`, resolved by `spawn_agent`'s `agent_type` — unlike Claude's agents,
these aren't files, they're config entries.

`codex/skills/` is empty for now — a skill there is only needed when the Codex flavour must
differ from the portable skill. Create `codex/skills/<name>/SKILL.md` and
re-run `setup.ps1 -Module codex`.

## Install

1. `setup.ps1 -Module codex` (Windows) or `./setup.sh -m codex` (Linux/WSL) — installs the
   Codex CLI (native installer), copies `config.toml` + `AGENTS.md` into `~/.codex/`, projects
   portable skills plus any `codex/skills/` variants into `~/.codex/skills/`, and removes the
   user-scope `codex` MCP entry that earlier setups registered in Claude Code. The removal only
   happens when both the `claude` CLI is on PATH and `~/.claude/settings.json` already exists
   (i.e. the claude module has run first); otherwise it is skipped with no changes to
   `~/.claude.json`.
2. `codex login` — interactive ChatGPT-account OAuth (run this yourself; one-time).

`-Module ai-agents` (`-m ai-agents` on Linux) runs Claude, then Codex, then Pi in one
invocation — Claude first satisfies the MCP-cleanup gate above — but `codex` remains
independently invocable on its own.

Verify:

```powershell
codex --version
codex exec "reply with: ok"     # standalone smoke test (after login)
codex exec --sandbox read-only -c approval_policy=never "reply with: ok"   # reviewer posture
```

## Model

`gpt-5.6-sol`, set in `config.toml`. Newer models may require ChatGPT login rather than an
API key — `codex login` (no flags) uses your ChatGPT account, which is what we want.

## Subagent model

By default, every subagent that Codex spawns, the `reviewer` and `fixer` roles included, runs
on `gpt-6.1-terra` at `medium` effort. The `[agents]` table in `config.toml` sets this with
`default_subagent_model` and `default_subagent_reasoning_effort`. The `config.schema.json` of
codex-cli 0.174.0 defines them as the model and effort of a spawned subagent when the spawn call
selects none. A role table cannot set a model (see "Skills").

A spawn from a `gpt-5.6-sol` session at `low` effort shows the effect. Without the two keys, the
subagent ran on `gpt-6.2-sol` at `low`. With them, it ran on `gpt-6.1-terra` at `medium`. Both
values come from the subagent's own session file in `~/.codex/sessions/` (2026-12-06). So without
the keys, Codex uses its own default model for a subagent.

The choice comes from a trial on 2026-12-06 with codex-cli 0.174.0. Each run gave one review prompt
for correctness and security bugs to `codex exec` at one model and effort. There were two small
Python diffs, each with 7 planted bugs and 3 decoys that look wrong but are correct, and 3 runs
per setting on each diff. `gpt-5.6-sol` at `medium` had one more run on the first diff, and
`gpt-6-luna` at `low` ran on the first diff only. Tokens and time are medians on the harder diff.

| Model | Effort | Bugs found | False alarms | Uncached input / output tokens | Time |
|---|---|---|---|---|---|
| `gpt-6.1-terra` | `medium` | 42 of 42 | 0 | 11k / 0.5k | 16 s |
| `gpt-6.1-terra` | `low` | 42 of 42 | 0 | 11k / 0.5k | 14 s |
| `gpt-6.2-sol` | `low` | 42 of 42 | 1 | 30k / 1.0k | 28 s |
| `gpt-6.2-sol` | `medium` | 42 of 42 | 0 | 30k / 1.4k | 33 s |
| `gpt-5.6-sol` | `low` | 42 of 42 | 0 | 37k / 1.4k | 32 s |
| `gpt-5.6-sol` | `medium` | 49 of 49 | 0 | 44k / 3.1k | 74 s |
| `gpt-6-luna` | `medium` | 36 of 42 | 1 | 28k / 1.0k | 24 s |
| `gpt-5.6-luna` | `medium` | 36 of 42 | 1 | 29k / 1.8k | 38 s |
| `gpt-5.6-luna` | `low` | 24 of 42 | 0 | 26k / 0.9k | 22 s |
| `gpt-6-luna` | `low` | 0 of 21 | 0 | 25k / 0 | 3 s |

`gpt-6.1-terra` found every planted bug with the fewest tokens. At `low` it gave line numbers 2 or
3 lines off in one run, and the review skills pass findings on by file and line, so it runs at
`medium`. The luna models reported only the first bug in some runs, and `gpt-6-luna` at `low`
answered without reading the diff. The trial did not compare prices per token, and it did not
test fixers, other languages, large diffs or the full lens briefs. The fixtures, scripts and
per-run results are in `evals/codex-subagent-model/`.
