# Pi

Tracked, non-secret Pi configuration and first-party resources. Install with
`setup.ps1 -Module pi` on Windows or `setup.sh -m pi` on Linux/WSL. `-Module ai-agents`
(`-m ai-agents` on Linux) runs Claude, Codex, and Pi together — a Pi failure there is
caught and does not block Claude or Codex — but `pi` remains independently invocable
on its own.

`settings.json` is authoritative for non-secret preferences and exact package references.
Each entry under `packages` pins an exact version (`npm:<name>@<version>`); Pi does not
auto-update them. To bump a pin, edit the version in `settings.json`, verify the package still
behaves as expected, then re-run `setup.ps1 -Module pi` (or `-Module ai-agents`) to project the
change. The Pi CLI itself (`@earendil-works/pi-coding-agent`) is unpinned but only installed
once — setup skips the `npm install` when `pi` is already on PATH, so later runs never update
it; bump it manually with `npm install --global @earendil-works/pi-coding-agent@latest`.
Pi credentials and session/authentication state remain in Pi's user directory and are
never copied by setup.

Extensions, prompt templates, and themes are projected as their existing whole-directory
resources: `setup.sh` links `pi/extensions/`, `pi/prompts/`, and `pi/themes/` wholesale into
`~/.pi/agent/`, and `setup.ps1` copies them there with hearth, so a single-file extension needs no `settings.json` entry —
`settings.json`'s `packages` array is only for `npm:<name>@<version>` pins installed via
`pi install`, not local files. `pi/extensions/git-guardrails.ts` blocks destructive git
commands from the shared `ai-agents/_shared/destructive-git-rules.json` (`git push`, `git reset --hard`,
`git clean -f`/`-fd`, `git branch -D`, `git checkout .`/`git restore .`, and a commit on the repo's
default branch unless `git config agent.allowDefaultBranch true` is set there), via Pi's
`tool_call` extension event (`pi.on("tool_call", ...)`, narrowed to the bash tool with
`isToolCallEventType("bash", event)`, blocking by returning `{ block: true, reason }`).
Its matching now quote-scrubs the command string before matching (ported from the more
refined `claude/block-destructive-vcs.ps1`)
so a destructive phrase quoted inside e.g. a commit message doesn't false-block, and
the push rule matches `push` only as git's subcommand, so `git stash push` and a message
that says push are allowed. The scrub also reads comments,
escapes, `$'...'` strings, command substitutions and `bash -c`/`eval`/`ssh` arguments, the same
way in all three guards, as the rules file's `_comment` describes.

`pi/extensions/ai-reference-guard.ts` hard-blocks AI/Claude/Codex/Copilot/co-authored-by
references from being written into a commit, PR, or Azure Boards item via Pi (issue #219,
layer 5), replacing a prompt-level rule that already failed once. It shares
`git-guardrails.ts`'s `tool_call` event shape and bash-tool narrowing but not its quote
handling: `git-guardrails.ts` scrubs quoted content away before matching so a destructive
phrase inside a commit message can't false-match a command-shape pattern, while this
extension matches its wordlist against recognized message-bearing flag values (message/
title/body/fields, quoted or unquoted), since that is exactly where a banned reference is
meant to land — scrubbing it away first would defeat the check on its own target case. It
denies `git commit`, `gh pr create`/`gh pr edit`, `az repos pr create`/`az repos pr update`,
`az boards ...`, and `az devops invoke` only when a recognized flag's value also matches the
wordlist, and denies `git commit --no-verify`/`-n` (including `-n` clustered anywhere in a
short-flag token, e.g. `-nm`) and `git push --no-verify` unconditionally, plus an exported
`SKIP_AI_REFERENCE_SCAN`/`SKIP_GITLEAKS=1` bypassing the git-hook layer the same way.

Scoped to work repos only, mirroring the git hooks' own scoping:
`git config --type=bool --get work.aiReferenceScan` (run via `execFileSync` with an argv array,
never a shell-interpolated string, so a crafted path can't be abused to run anything beyond a
safely-failing `git` lookup) must print `true`. `git/gitconfig-work` sets that key for the repos
that get the work identity. If the key is unset or false, the extension allows everything. The check runs
against the actual target repo of the command's `git commit`/`git push` when it carries
`-C <path>`, `--git-dir` or `--work-tree` (all passed on in their original order, as git
applies them), not just the
extension's inherited cwd; `cd <path> && git ...` shell-state tracking remains a known,
accepted limitation.

The wordlist (`ai-agents/_shared/banned-ai-terms.txt`, one case-insensitive `\b`-bounded ERE
per line; `!` lines are exempt names such as `CLAUDE.md` and `.claude`, deleted from the
message content before the match) is read from a sibling file projected next to `~/.pi/agent/` (its own entry in `setup.sh` and
`hearth.jsonc`, deliberately OUTSIDE the whole-directory `extensions/` link so the file doesn't
land inside this tracked repo). Path resolution tries a
relative-to-this-module candidate first, falling back to a `$HOME`-derived candidate, since
directory-junction resolution behavior for `import.meta.url` isn't guaranteed consistent
across loaders. A missing or unreadable wordlist (both candidates absent) fails closed
(blocks with a reason naming the path); every other non-match condition fails open.
Visibility check: Pi's `tool_call` event also exposes
`edit` and `write` tool calls with their full `path`/`edits[].newText`/`content` payloads
(confirmed in the installed package's extension types), so staged-content leaks via those
tools are technically visible to an extension — but this extension does not scan them,
because the wordlist's bare product-name terms (`\bClaude\b`, `\bCodex\b`, `\bSonnet\b`, …)
would self-block edits to this repo's own legitimate files (this README, `claude/CLAUDE.md`,
the extension's own source) with no narrower scope defined for that surface.

`pi/extensions/project-brain-autoload.ts` injects the active project-brain initiative's
`core.md` + `STATUS.md` once per session, mirroring Claude Code's and Codex's own
SessionStart hooks (#186). It uses Pi's `before_agent_start` extension event (the only one
that can return a message into the conversation — `session_start` is side-effect only),
gated by a flag reset on Pi's `session_start` event so injection recurs once per session
rather than once per process. Rather than reimplementing the resolve-and-read procedure in
TypeScript, it shells out to the same
`ai-agents/skills/project-brain/scripts/session-start.ps1` the Claude Code and Codex hooks
run (projected to `~/.pi/agent/skills/project-brain/scripts/session-start.ps1`), feeding
it a SessionStart-shaped `{ cwd }` JSON payload on stdin and forwarding
`hookSpecificOutput.additionalContext` from its JSON stdout — one resolver implementation
shared across all three runtimes. The `pwsh` child runs via `-Command` with explicit
`[Console]::InputEncoding`/`OutputEncoding = [System.Text.UTF8Encoding]::new()` preambles
(not `-File` directly): PowerShell 7 falls back to the legacy OEM codepage for stdin/stdout
when spawned without an attached console (as Node's `execFile` does), which silently
mangles multi-byte characters — a non-ASCII `cwd` going in, or characters read from
`core.md`/`STATUS.md` (e.g. "→") coming back out as invalid JSON.
Scoped to this extension's own invocation only, not a `session-start.ps1` change, so
Claude Code's and Codex's hook invocations are unaffected.

`pi/extensions/workspace-wiki.ts` brings the shared planning rule in
`ai-agents/AGENTS.d/workspace-wiki.md` to Pi (#218): read the workspace's Home Repo wiki
before planning, and offer to record the durable facts planning surfaces. Claude Code and Codex
load that rule through the global `AGENTS.md`, which Pi does not load. Once per session, on
`before_agent_start`, the extension finds the wiki the way the rule says (the `brains.json`
entry whose scope is the longest ancestor of cwd, with path `<scope>/gateroom/brain`, and a
`<scope>/gateroom/wiki/index.md`) and injects the wiki path plus the rule's text. It reads the
rule relative to its own module in the repo, or else from `~/.pi/agent/AGENTS.d/`, which setup
links to `ai-agents/AGENTS.d/`. A missing or unreadable file injects nothing.

Skills are projected as individual children into `~/.pi/agent/skills/` from:

1. `ai-agents/skills/`;
2. `pi/skills/`, with Pi-native names winning collisions.

Setup converts the former repository-managed whole `skills` link only when its resolved
target is exactly this repository's `pi/skills`; unmanaged destinations and entries are
preserved.

The shared `council` skill is a portable prompt orchestration
contract, not an executable engine. Pi uses the pinned `pi-subagents` package as its
isolated-worker adapter. Quick mode is the default; debate is opt-in, and `--codex` fails
before dispatch on a default Pi install because no independent external adapter is
configured. The shared skill intentionally does not name package-specific tools. Exact Pi
skill invocation and package result semantics still require a smoke test against the
installed versions rather than a guessed command example.

`code-review`, `refine-until-ready`, and `fix-findings` (the review and fix skills) are portable
too, projected here from `ai-agents/skills/` alongside `council`. `code-review`'s lens and
validation subagents need something `council`'s critics don't: a read-only tool allowlist. On Pi
this is each spawned child's `tools:` frontmatter, set to `read, grep, glob` for a lens and
`read, grep, glob, bash` for a validator, which may run read-only commands to reproduce a claim
(see `ai-agents/skills/_shared/lenses.md`). The field is confirmed present in the pinned
`pi-subagents@0.60.0` shipped source (`RunnerSubagentStep.tools?: string[]`,
`src/runs/shared/parallel-utils.ts`). `tools` is an agent-definition frontmatter field, not a
per-call parameter, at this version too (there is no `tools` field on the public `subagent`
tool-call schema), so the dispatch mechanism is unaffected by 0.41.0 removing the top-level
`tasks[]` call shape in favor of `workflowScript`. Dispatch uses ad-hoc
multi-call (repeated single-child `subagent({ agent, task })` calls in one turn), matching
`council`'s unscripted isolated-worker contract. This is reasoned from pinned-source evidence,
not from a live Pi run. The
findings store's sole-writer invariant (reviewers/fixers return text, never write the store
themselves) holds under Pi because a child's `outputMode` defaults to `"inline"` at the pinned
version, confirmed in source (`src/shared/settings.ts`: `task.outputMode ?? config.outputMode ??
"inline"`). Note the added `config.outputMode` term: a project or user `subagents` config could
set a global `outputMode: "file-only"` default, which would override this default for every
child; this repo's `pi/settings.json` sets no such config, so the invariant holds as installed.
