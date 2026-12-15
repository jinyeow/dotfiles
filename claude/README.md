# claude

Config for [Claude Code](https://claude.ai/code).

## Binary install method

Install the Claude Code CLI with the **native installer** (`irm
https://claude.ai/install.ps1 | iex` on Windows → `~\.local\bin\claude.exe`),
**not** via Volta/npm-global. A Volta-managed npm-global install conflicts with
Claude Code's own background auto-updater: both mutate the same install, leaving
the PATH shim out of sync with Volta's package dir and printing `'"...\bin\
claude.exe"' is not recognized as an internal or external command` mid-update
(the updater shells through Volta's `claude.cmd` while the 240 MB exe is being
swapped). The native install self-updates cleanly with no Volta in the loop.
Verify with `claude doctor` (install method = native) and `Get-Command claude`
(resolves to `~\.local\bin`, no Volta entries). This repo only tracks the
*config* under `~/.claude`, not the binary.

## Setup bootstrap boundary

`setup.ps1 -Module claude` and `setup.sh -m claude` independently bootstrap the
Claude Code CLI when it is missing, using the native installer above (never
npm/Volta). The installer is run before any Claude configuration, skills, agents,
or other resources are placed. If bootstrap fails or the executable is still not
available, setup emits the manual install and re-run commands and stops without
mutating `~/.claude`. Re-run the module after putting `claude` on `PATH`.

`-Module ai-agents` (`-m ai-agents` on Linux) runs Claude, Codex, and Pi together — see
the root `README.md` — but `claude` remains independently invocable on its own.

Dry-run mode only previews the native bootstrap and existing projections; it does
not download or change the machine.

## Files

| File / Directory | Installed to | Notes |
|---|---|---|
| `settings.json` | `~/.claude/settings.json` | Theme, effort level, editor mode, hooks, statusline, sets `model: "opus"` (latest Opus) with per-model effort in `modelSettings` |
| `CLAUDE.md` | `~/.claude/CLAUDE.md` | Claude-specific instructions; imports the installed `~/.claude/AGENTS.md` via `@~/.claude/AGENTS.md`, which loads whether `CLAUDE.md` is a symlink or a copy |
| `../ai-agents/AGENTS.md` | `~/.claude/AGENTS.md` | Shared coding conventions (single source). The `codex` module installs the same file to `~/.codex/AGENTS.md` so Claude Code and Codex CLI agree. See `../codex/README.md`. |
| `../ai-agents/AGENTS.d/` | `~/.claude/AGENTS.d/` | Progressive-disclosure satellite files `AGENTS.md` links out to on demand (e.g. git worktrees, project brain), placed as one directory. Also placed in `~/.codex/AGENTS.d/`, and in `~/.pi/agent/AGENTS.d/` for Pi's `workspace-wiki.ts` extension. |
| `statusline-command.sh` | `~/.claude/statusline-command.sh` | Token usage statusline script |
| `no-claude-session-trailer.sh` | `~/.claude/no-claude-session-trailer.sh` | PreToolUse hook (wired in `settings.json`) that hard-blocks AI/Claude/Codex/Copilot/co-authored-by references from landing in a commit, PR, or Azure Boards item, and denies git's `--no-verify` outright (issue #219) |
| `../ai-agents/_shared/banned-ai-terms.txt` | `~/.claude/banned-ai-terms.txt` | Wordlist `no-claude-session-trailer.sh` reads as a sibling file — shared with the same hook's Codex and Pi ports |
| `block-destructive-vcs.ps1` | `~/.claude/block-destructive-vcs.ps1` | PreToolUse(Bash\|PowerShell) hook that denies destructive git (`push --force`, `+<refspec>` or `--mirror`, `reset --hard`, `clean -f`, `branch -D`, `checkout -- .`, `restore .`). Reads its rules from a sibling `destructive-git-rules.json`, else from `ai-agents/_shared/` through its symlink target or `$env:DOTFILES` |
| `block-pwsh-in-bash.ps1` | `~/.claude/block-pwsh-in-bash.ps1` | Denies PowerShell mis-sent to the Bash tool, pointing at the PowerShell tool. `block-destructive-vcs.ps1` runs it in the same process for Bash calls |
| `block-git-commit-heredoc.ps1` | `~/.claude/block-git-commit-heredoc.ps1` | Denies `git commit -F -` with a here-string as an argument on the PowerShell tool, and names the forms that work. `block-destructive-vcs.ps1` runs it in the same process for PowerShell calls |
| `lint-powershell.ps1` | `~/.claude/lint-powershell.ps1` | PostToolUse(Edit\|Write) hook that runs PSScriptAnalyzer on edited `.ps1/.psm1/.psd1` and feeds findings back |
| `warn-legacy-files.ps1` | `~/.claude/warn-legacy-files.ps1` | PreToolUse(Edit\|Write) hook that asks to confirm before editing legacy/do-not-touch dotfiles (scoped to `$env:DOTFILES`) |
| `warn-hardcoded-secrets.ps1` | `~/.claude/warn-hardcoded-secrets.ps1` | PostToolUse(Edit\|Write) hook that warns when written content looks like a hardcoded secret |
| `warn-reasoning-extraction.ps1` | `~/.claude/warn-reasoning-extraction.ps1` | UserPromptSubmit + PreToolUse(Edit\|Write) hook that flags reasoning-extraction phrasing that trips Fable-5's `reasoning_extraction` → Opus fallback |
| `block-bundled-lenses.ps1` | `~/.claude/block-bundled-lenses.ps1` | PreToolUse(Agent) hook in the `factory-orchestrator` agent's frontmatter that denies a subagent carrying two or more `code-review` lenses |
| `ai-agents/skills/<name>/` | `~/.claude/skills/<name>/` | Portable custom skills (also projected to Codex and Pi) |
| `claude/skills/<name>/` | `~/.claude/skills/<name>/` | Claude-native skills and projected Claude support content |
| `ai-agents/_shared/` | — | Holds `banned-ai-terms.txt` and `destructive-git-rules.json`, each placed individually beside the hooks that read them (see above); not projected as a skill |
| `ai-agents/agents/<name>.md` | `~/.claude/agents/<name>.md` | User-scope subagents (whole dir placed) |
| `output-styles/<name>.md` | `~/.claude/output-styles/<name>.md` | Output styles (whole dir placed); active style pinned by `outputStyle` in `settings.json` |

**Install method.** `settings.json`, `CLAUDE.md`, `AGENTS.md`,
`statusline-command.sh`, `no-claude-session-trailer.sh`, `banned-ai-terms.txt`, and the eight pwsh hook scripts
(`block-destructive-vcs.ps1`, `block-pwsh-in-bash.ps1`, `block-git-commit-heredoc.ps1`, `lint-powershell.ps1`,
`warn-legacy-files.ps1`, `warn-hardcoded-secrets.ps1`, `warn-reasoning-extraction.ps1`, `block-bundled-lenses.ps1`) are
placed in `~/.claude`.
On Linux, `setup.sh` symlinks them and each skill directory, so edits flow both ways: Claude
Code writing `settings.json`, or `/memory` appending to `CLAUDE.md`, updates the repo file.

On Windows, `setup.ps1` runs hearth (`hearth.jsonc`'s `claude` module), which copies them,
and `destructive-git-rules.json` beside `block-destructive-vcs.ps1`.
A change made on the machine, such as Claude Code writing `settings.json` or an agent made
with `/agents`, changes only the copy, and `hearth plan claude` lists it as Drift until you
copy it back to the repo. `herdr integration install claude` also writes to
`~/.claude/settings.json`, so after you change `claude/settings.json` in the repo,
`hearth apply claude` stops on a Conflict: run `hearth apply claude --force --backup`, then
`setup.ps1 -Module herdr` to add herdr's hook back. When a file leaves `hearth.jsonc`, the next
apply deletes the copy it placed, and `--backup` keeps a copy of it.

## Settings

| Setting | Value | Notes |
|---|---|---|
| `effortLevel` | `medium` | Default thinking effort |
| `outputStyle` | `concise-plus` | Custom style from `output-styles/concise-plus.md` — enforces the AGENTS.md output contract (lead with the answer, no sycophancy/filler, tight bullets, no AI-sounding wording condensed from the `write` skill's Tell Catalog) at system-prompt level, which is a stronger lever than CLAUDE.md-imported instructions alone. `keep-coding-instructions: true` keeps the default coding behaviour |
| `theme` | `auto` | Follows the terminal's light/dark mode. Checked readable for diff and Write blocks under herdr on Windows Terminal. The earlier `dark-ansi` pin worked around Zellij, where `auto` truecolor diff backgrounds blended into the pane (see `docs/zellij-windows-terminal-colors.md`) |
| `editorMode` | `vim` | Vim keybindings in the prompt input |
| `defaultShell` | `powershell` | Shell for the input-box **`!` bang** commands. `powershell` → **pwsh 7** (Claude Code auto-detects `pwsh.exe`, falling back to `powershell.exe` 5.1 only if absent), matching this repo's pwsh-native posture. The Claude Code default is `bash` on every platform (no Windows auto-flip), which is why `!` ran bash before. No per-command override exists — `!` always uses this shell, so run a one-off bash line via `! bash -c '…'` |
| `env.CLAUDE_CODE_USE_POWERSHELL_TOOL` | `1` | Turns on the PowerShell tool in every project. When the tool is on, Claude uses PowerShell as the primary shell. The Bash tool stays available for POSIX work, and `block-pwsh-in-bash.ps1` denies PowerShell sent to it. The PowerShell tool does not load the PowerShell profile |
| `env.AZURE_MCP_COLLECT_TELEMETRY` | `false` | Turns off Azure MCP telemetry for any Azure MCP server a session starts. The `azure` plugin's telemetry hook honours it too, if the plugin is ever turned back on |
| `enabledPlugins` | LSP plugins on; `azure@claude-plugins-official` off | The `azure` plugin is off because it ran a beta Azure MCP server with writes allowed, a telemetry hook on every tool call, and copies of two vendored skills. The pinned, read-only `azure` MCP replaces it (see [Azure MCP](#azure-mcp)) |
| `autoMemoryEnabled` | `false` | Turns off Claude Code auto-memory in every project. Durable facts go to `ai-agents/AGENTS.md`, `claude/CLAUDE.md`, a repo doc, or the project brain |
| `cleanupPeriodDays` | `365` | Keeps session transcripts for a year before Claude Code deletes them. `powershell/Scripts/Save-AgentTranscript.ps1` archives them monthly, so the archive keeps a transcript after this cleanup deletes it |
| `agentPushNotifEnabled` | `true` | Mobile push notifications (cloud/background agents — not local CLI) |
| `teammateMode` | `in-process` | How spawned **teammates** execute (`auto`/`tmux`/`iterm2`/`in-process`). Pinned to `in-process` so agent teams run inline and spawn **no panes**. At `auto`, Claude's backend detection sees `$TMUX` (psmux sets it) and picks the tmux backend, which emits a hardcoded POSIX launch line (`cd . && env VAR=x 'path/to/claude' .`) that is invalid in a pwsh pane — panes open to a bare prompt and the fan-out silently does nothing ([#42848](https://github.com/anthropics/claude-code/issues/42848); psmux-as-a-backend [#34150](https://github.com/anthropics/claude-code/issues/34150) is closed/not-planned). Revisit if upstream ships a shell-aware launch formatter. Note: this pin is global, so it also disables *working* bash panes under real tmux on Linux. Claude Code has no user-scope `settings.local.json`, so a Linux override would need its own `~/.claude/settings.json` or a per-project `.claude/settings.local.json`. Ordinary **subagents** (Agent/Task tool) are unaffected — they always ran in-process |
| `preferredNotifChannel` | `terminal_bell` | Built-in bell on the **needs-input** notification → marks the Zellij tab |
| `hooks` | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop, Notification | SessionStart: loads the project-brain context, and on a new session shows you a one-line banner with the skill chain and the `/i-have-adhd` reminder, plus, in a cloud Factory session, a reminder to sign in when Codex is signed out. UserPromptSubmit: warns on reasoning-extraction phrasing (Fable-5 fallback). PreToolUse: hard-blocks AI/Claude/Codex/Copilot/co-authored-by references from a commit, PR, or Azure Boards item (and denies git's `--no-verify`), denies destructive git, denies PowerShell mis-sent to the Bash tool, denies a `git commit -F -` here-string argument on the PowerShell tool, asks to confirm edits to legacy dotfiles, and asks before writing a reasoning-extraction phrase into config. PostToolUse: PSScriptAnalyzer lint-on-edit and hardcoded-secret warn. Stop: local completion alert. Notification: local completion alert — see Hooks and Notifications. For an end-of-session self-review, run the portable `wrapup` skill (`/wrapup`) before `/clear`/`/compact`/quitting — `SessionEnd`/`PreCompact` hooks can't force the model to answer (see Hooks) |
| `statusLine` | command | Runs `statusline-command.sh` |

## Hooks

Beyond the notification beeps, `settings.json` wires a project-brain loader, deterministic
guardrails, and a lint pass. The seven pwsh hooks read the hook
JSON on stdin and are invoked through `bash` (so `~` expands) as
`pwsh -NoProfile -File ~/.claude/<script>.ps1`; they need
**pwsh** on PATH, and the lint hook additionally needs the **PSScriptAnalyzer** module (it
self-skips if absent). All allow silently and only emit JSON when they act.

| Event / matcher | Script | Behaviour |
|---|---|---|
| `SessionStart` | `skills/project-brain/scripts/session-start.ps1` | Resolves the session cwd to a project-brain initiative and injects its `core.md` + `STATUS.md` via `additionalContext`. Lives inside the `project-brain` skill directory (placed with the skill, not a top-level file); fails safe — any error or no match exits 0 with no output |
| `SessionStart` (`startup`) | inline `printf` in `settings.json` | Prints only a `systemMessage`, so you see a one-line banner with the skill chain from `ai-agents/AGENTS.md` (Authoring agent tooling) and a reminder that `/i-have-adhd` exists. Plain stdout from a SessionStart hook would go into Claude's context instead. It runs on a new session only, not on resume, `/clear` or compaction. `tests/agent-skills.Tests.ps1` checks that the chain matches `AGENTS.md` and that each skill exists. A second inline command in the same entry shows a `systemMessage` to run `codex login --device-auth` when `FACTORY_CLOUD` is `1`, `codex` is on `PATH` and `codex login status` fails. The Factory cloud environment (`claude/cloud/environments/factory/README.md`) sets `FACTORY_CLOUD=1` and installs Codex in a fresh container, so the reminder shows at the start of each of its sessions. Elsewhere it prints nothing |
| `PreToolUse` (Bash\|PowerShell) | `no-claude-session-trailer.sh` | Hard-blocks AI/Claude/Codex/Copilot/co-authored-by references (`ai-agents/_shared/banned-ai-terms.txt`) from a `git commit`, PR create/update (`gh pr`/`az repos pr`), or Azure Boards update (`az boards`/`az devops invoke`) — the wordlist is matched only against recognized message-bearing flag values (`-m`/`--title`/`--body`/`--fields`/etc., plus `gh pr create\|edit`'s own `-t`/`-b`), not the whole raw command line, so a path segment like `claude/settings.json` can't self-block; denies `git … commit`/`push` using `--no-verify` outright, and `-n` clustered anywhere in a short-flag token (e.g. `-nm`) as `--no-verify`'s short form (`git push -n` means `--dry-run`, not `--no-verify`, and stays allowed), since that bypasses the global git hooks carrying the same scan (see `git/README.md`); an exported `SKIP_AI_REFERENCE_SCAN`/`SKIP_GITLEAKS=1` bypassing those same hooks is denied too. Scoped to work repos only (`git config --type=bool work.aiReferenceScan` must be `true`; `git/gitconfig-work` sets it, and unset or false means no scan), mirroring `git/README.md`'s `commit-msg` scoping — the check runs against the actual target repo of the command's `git commit`/`git push` (or, failing that, its `git … --no-verify`) when it carries `-C <path>`, `--git-dir` or `--work-tree` (quoted or bare, single- or multi-word; all passed on in their original order, as git applies them), not just the hook's inherited cwd, so `git -C "<work-repo>" commit --no-verify -m "..."` from an unrelated cwd is still caught; `cd <path> && git ...` shell-state tracking remains a known, accepted limitation. The wordlist's `!` lines are exempt names (`CLAUDE.md`, `CLAUDE.local.md`, `.claude`, `.codex`), deleted from the message content before the match, so `docs: update CLAUDE.md` passes. Fails closed only when the wordlist itself is missing/unreadable — the installed sibling path resolves it, but a run straight from this repo (no wordlist sibling under `claude/`) fails closed the same way (issue #219) |
| `PreToolUse` (Bash\|PowerShell) | `block-destructive-vcs.ps1` | Denies destructive **git** — `push --force` or a `+<refspec>` push (allows `--force-with-lease`), `reset --hard`, `clean -f`, `branch -D`, `checkout -- .`, `restore .` (allows `restore --staged .`). jj is left ungated (its op-log makes rewrites recoverable). The rules come from `ai-agents/_shared/destructive-git-rules.json`, which the Codex and Pi guards also read. A missing or invalid rules file denies every git command. Strips quoted substrings before matching (escape-aware, so an escaped quote in a message doesn't mangle the match), except content that matches the shared `keepQuoted` pattern (one word with no blank: a flag, a subcommand, a `+refspec`, a `.` pathspec), which is unquoted in place, so a quoted flag is still denied. The same scrub drops `#` comments, reads backslash escapes, `$'...'` strings and line continuations, keeps `$(...)` and backtick substitutions from a quoted string (except a `$(cat <<'EOF' ...)` message), and matches the quoted argument of `bash -c`, `sh -c`, `zsh -c`, `eval` or `ssh <host>` as a command, as the rules file's `_comment` describes; the Codex and Pi guards scrub the same way. Then asks before a commit or push on the repo's default branch (`origin/HEAD`, checked in the payload's `cwd`), unless `git config agent.allowDefaultBranch true` is set in that repo; an agent setting that key is denied |
| `PreToolUse` (Bash) | `block-pwsh-in-bash.ps1` (run in-process by `block-destructive-vcs.ps1`) | Denies PowerShell sent to the Bash tool (a segment that *starts* with `pwsh`/`powershell`, `$env:`, or a `Verb-Noun` cmdlet), pointing at the PowerShell tool. Command-position only, so a cmdlet quoted as a search string is allowed. Splits on a lone `&` as well as `&&`/`\|`/`;` (so a backgrounded cmdlet isn't hidden in the second segment) against an extended verb list beyond the common `Get`/`Set`/`New` |
| `PreToolUse` (PowerShell) | `block-git-commit-heredoc.ps1` (run in-process by `block-destructive-vcs.ps1`) | Denies a line that runs `git … commit … -F -` (or `-F-`, `--file -`, `--file=-`) and ends by opening a here-string (`@'` or `@"`). PowerShell passes that here-string to git as an argument instead of stdin, so git reads the message as a pathspec and the commit fails. The deny names the forms that work: `git commit -m @'…'@`, a here-string piped into `git commit -F -`, or `-F <file>`. A here-string piped into git is allowed |
| `PreToolUse` (Edit\|Write) | `warn-legacy-files.ps1` | Emits an `ask` decision (pause-and-confirm) before editing a legacy/do-not-touch dotfile (`vim/`, `i3/`, `mpd/`, `ncmpcpp/`, `postgres/`, `ruby/`, `Xresources.d/`, `urxvt/`, `etc/`, `scripts/`, `config/` subdirs `bspwm`, `rofi`, `sxhkd`, `direnv`, `ranger`, and the files `ctags` and `wgetrc`). `bash/` and `tmux/` stay unguarded. Scoped to `$env:DOTFILES` so it never fires on same-named files in other repos; no-ops if `$env:DOTFILES` is unset |
| `PostToolUse` (Edit\|Write) | `lint-powershell.ps1` | Runs PSScriptAnalyzer on an edited `.ps1/.psm1/.psd1` (using the nearest ruleset — `.vscode/PSScriptAnalyzerSettings.psd1` or the project root's, whichever it hits first walking up; the walk stops at the project boundary `.git`/`.jj`, so a stray ruleset in `$HOME` can't govern every repo) and feeds findings back via `additionalContext`. Fails open silently — no output — even when `Invoke-ScriptAnalyzer` itself throws (e.g. a malformed ruleset file), same as the PSSA-absent no-op |
| `PostToolUse` (Edit\|Write) | `warn-hardcoded-secrets.ps1` | Scans written content (Write `content` / Edit `new_string`) for secret-shaped assignments (api-key/secret/token/password with a quoted literal, private-key blocks, AWS access-key ids) and warns via `additionalContext`. A quoted placeholder value starting with `$` or `{` (e.g. `="$env:X"`, `="{{token}}"`) is excluded, so env-var refs and template placeholders don't false-fire. Global (secrets are bad anywhere); reports only rule names, never values |
| `UserPromptSubmit` | `warn-reasoning-extraction.ps1` | Warns via `additionalContext` (never denies) when the submitted prompt asks for step-by-step reasoning / chain-of-thought, phrasing that can trip a `reasoning_extraction` refusal on current Claude models (Claude Code shows a transcript notice). Nudges Claude to read it as a request for short rationale + assumptions + evidence |
| `PreToolUse` (Agent), `factory-orchestrator` only | `block-bundled-lenses.ps1` | Wired in the agent's frontmatter. Denies an Agent call that carries two or more `code-review` lenses: its description mentions "lens" and names two lenses, or its prompt holds or points at (`lenses.md "Bugs"`) two lens charters from `ai-agents/skills/_shared/lenses.md`. Any other call, or a payload or `lenses.md` it cannot read, is allowed. Frontmatter hooks run in `-p` only for a user-level agent (`~/.claude/agents/`): a `-p` session does not trust a project folder, so a project-level agent's hooks are skipped |
| `PreToolUse` (Edit\|Write) | `warn-reasoning-extraction.ps1` | Same script, config-write guard: emits an `ask` only when a reasoning-extraction phrase is being written into a config/prompt-bearing file (`CLAUDE.md`, `AGENTS.md`, `*SKILL.md`, `agents/*.md`, `codex/**`) — a *standing* instruction persisted into config. Strips quoted substrings before matching (so docs that quote the phrase to ban it don't self-trigger) plus a negation guard; reports rule names only |

A `SessionEnd`/`PreCompact` hook was tried for an end-of-session self-review reminder and
removed: `SessionEnd` fires after the session has already torn down (and `/clear` wipes the
terminal before/as it fires), and `PreCompact`'s `systemMessage` is a UI notice, not context
fed to the model — neither path grants the model a turn to actually answer. Use the portable
`wrapup` skill (`/wrapup`) instead: it runs while the session is live, so the model answers in
its own turn before you `/clear`/`/compact`/quit.

**Lint caveat:** the PostToolUse hook lints only the *single edited file* — it is a fast
inner-loop nudge, **not** a substitute for the full `-Recurse` run CI does over the whole
source tree (a per-file pass can miss violations in untouched files). It is non-blocking
(`additionalContext`, not `decision: block`), so findings are surfaced for fixing without
halting the turn.

### Azure MCP

The user-scope `azure` MCP (`mcp__azure__*`) comes from `setup.ps1 -Module azuremcp`. It runs the
`Azure.Mcp` .NET global tool pinned at 3.0.0 as `azmcp server start --read-only` with these
namespaces: `subscription`, `group`, `role`, `policy`, `monitor`, `advisor`, `pricing` and
`insights`. With `--read-only` the server itself refuses writes, so a permission rule or the auto
mode classifier can't approve one. It signs in through the Azure CLI (`az login`). To change the
namespaces, edit `$namespaces` in `Install-AzureMcp` and the `[mcp_servers.azure]` table in
`codex/config.toml` together (a test compares them), then re-run the module. To move the pin,
change `$version`; the module updates or downgrades an installed copy to match.

The plugin's Azure skills went with it. The vendored copies of `azure-compliance` and
`azure-enterprise-infra-planner` were dropped too, after transcripts showed no use; the
`skills-custom-2026-11` tag keeps their last copies.

## Notifications

Alerts when Claude finishes (`Stop`) or is waiting on you (`Notification`), tuned for
the `Claude → Zellij → Windows Terminal` stack:

- **Audible beep** is the most reliable signal. Both hooks run `pwsh -NoProfile -Command
  "[console]::beep()"`, which goes through the system speaker and bypasses Zellij and
  Windows Terminal — so it reaches you even when WT is unfocused or minimized, provided audio
  is on (a muted/absent audio endpoint silences it).
- **Zellij tab mark** is the in-multiplexer indicator. A terminal bell (`BEL`) emitted
  inside a pane is **caught by Zellij** (it flags the tab) and is **not** forwarded out to
  Windows Terminal — so WT's own bell/taskbar-flash style never fires from inside Zellij.
  The tab mark is reliable on **needs-input** (Claude emits the `BEL` itself via
  `preferredNotifChannel: terminal_bell`) and best-effort on **done** (the `Stop` hook
  writes `[char]7`; whether a hook subprocess's `BEL` reaches the pane is not guaranteed).

PowerShell-native by design (this is a pwsh machine) — no `bash`/`printf '\a'`/`/dev/tty`.
For a visual toast on completion, replace the `Stop` hook's beep with
`New-BurntToastNotification -Text 'Claude Code','Done'` (needs `Install-Module BurntToast`);
the `Notification` hook still beeps unless you swap it too.

## Statusline

`statusline-command.sh` reads the JSON context piped by Claude Code and outputs
a statusline of the form
`Opus | 12.4k (1%) | 5h 70% (resets 2h14m) | ±main ↑2 *3 ?1 | PR#1234 ✓`.
Requires `jq` and `git`.

The context segment shows the used-token count and a percentage
(`12.4k (1%)`) — no context-window size or `tokens` label. The percentage is
computed from `used / context_window_size`, the denominator taken straight from
the JSON's `context_window.context_window_size` (200000, or 1000000 for
extended-context models). The JSON's own `used_percentage` is **not** used here:
it reflects Claude Code's internal compaction threshold rather than the model's
actual context limit.

The git segment (from `.workspace.current_dir`) mirrors the PowerShell prompt's
colors: `±branch` red when dirty / yellow when clean (`wt:` prefix in a worktree),
`↑N` ahead (green) / `↓N` behind (red) / `↕` diverged, and per-category file
counts `+N` staged (green), `*N` modified (yellow), `?N` untracked (magenta),
`!N` conflicts (red). Each count is omitted when zero; the whole segment is
absent outside a git repo. The `*N` modified count reads the porcelain worktree
column, so unstaged deletions and type-changes (`D`/`T`) count as modified/dirty
too, not just `M`.

The `5h` segment always shows the 5-hour window usage
(`rate_limits.five_hour.used_percentage`) and appends a countdown to the window
reset (`resets 2h14m`, or `resets 14m` under an hour) derived from `resets_at`.
The 7-day window is not shown.

The PR segment appears only while an open PR exists for the branch (`.pr`):
`PR#N` plus a review-state glyph — `✓` approved (green), `✗` changes_requested
(red), `⋯` pending (yellow), `(draft)` for drafts (plain). Rendered as plain
colored text, not an OSC8 hyperlink, because the Zellij + Windows Terminal stack
mishandles escape sequences (see `docs/zellij-windows-terminal-colors.md`).

## Skills

`ai-agents/skills/` holds portable global skills, while `claude/skills/` holds Claude-native skills and Claude support content. See `../ai-agents/README.md` for the full portable-skill roster with descriptions. Each portable or Claude-native subdirectory is projected individually:

```
ai-agents/skills/
  my-skill/
    SKILL.md            ← skill definition (frontmatter: name + description)
    commands/           ← optional: sub-workflow files that SKILL.md tells the agent to read
    references/         ← optional: progressive-disclosure docs loaded on demand
```

The installer places each skill directory in `~/.claude/skills/` (a symlink on Linux, a
copy by hearth on Windows), making it available in every project. To add a portable skill, create its subdirectory under `ai-agents/skills/`; for a
Claude-native skill, use `claude/skills/`. The review-support contract lives at the portable
`ai-agents/skills/_shared/` and is projected alongside every other portable skill — see
`../ai-agents/README.md`.
Re-run `setup.ps1 -Module claude` afterward.

The codex module projects only portable skill directories into `~/.codex/skills/`,
so Codex CLI reads portable skills from the same source. Claude-native skills remain private
to Claude Code. See `../codex/README.md` → Skills, and re-run `setup.ps1 -Module codex` after
adding a portable or Codex-native skill so Codex picks it up as well.

Claude-native skills:

- **`azure-boards-organiser`** — Manage Azure DevOps Boards work items for a Scrum
  process: read and write PBIs, Bugs, and Tasks; run sprint and backlog WIQL queries;
  enrich, decompose, prioritise, and report. Needs a one-time local setup: copy its
  `config.example.json` to `config.json` (gitignored) and fill in your ADO project / team /
  iteration root. The org also comes from `config.json` and is passed on every `az` call; the
  `az devops configure` default is not used. Its sub-workflows live in `commands/` and are read
  on request, not registered as slash commands. Prefers the Azure DevOps MCP
  server when connected and falls back to PowerShell-native `az boards` CLI.

`council` is a shared, cost-bounded prompt orchestration contract for adversarial review
of a **non-diff artifact**. Claude's native isolated workers receive portable critic/chair
contracts; there are no named council custom agents. `/council ...` defaults to quick
(three critics + chair); add `--debate` for four critics plus rebuttals, and `--codex` only
when an external Codex seat is explicitly wanted. Charter seats are limited to 2–5 and
normal calls to 12. A positional panel (`/council code <target>`) pins it. Reports use `.agents/council/reports/`. For branch
diffs/PRs use `code-review`.

The portable `walk-me-through-it` skill is the post-`implement` mentoring stage of the main flow: it
walks the user through a diff like a senior pairing with a junior (checkpoint tour /
overview-then-Q&A / socratic, chosen at start or via `--mode`), chunked into narrative beats and
framed against the driving spec/ticket when one can be found. It explains rather than judges —
findings stay with `code-review`. It keeps a two-grain **learner profile** seeded
into every tour and updated at close-out (delta shown for veto): general-skill observations in
`~/.claude/learner-profile.md` (untracked, created on first use), domain-specific ones in the
resolved project-brain's `learner.md`.

The review and fix skills are portable (`ai-agents/skills/`) and compose around the portable
`_shared/` contract. `code-review` runs the Standards, Spec, Bugs and Scope lenses on every diff, plus
the Security, Performance, Tests, Architecture, Pipelines, Docs and Comments lenses when the diff touches
their area. It validates every finding against the code, rates it likelihood × impact, and
writes confirmed findings to the findings store. `fix-findings` consumes that store and applies minimal fixes
(parallel, partitioned by conflict-set, one commit per fix-unit). `refine-until-ready` is the thin
orchestrator that runs the two each cycle until nothing blocking is left or a rail stops it. On
Claude Code each lens is an `Agent` tool call restricted to `Read`, `Grep` and `Glob`, and each
validator adds `Bash` to reproduce a claim (`ai-agents/skills/_shared/lenses.md`). The same skills also project to Codex CLI and Pi. Pi
expresses the read-only scoping through `pi-subagents`' `tools:` frontmatter. Codex dispatches
the `reviewer` and `fixer` roles in `codex/config.toml` through its native `spawn_agent` tool;
those roles carry description-only guidance, so enforcement is the session's own top-level
`sandbox_mode` (see `codex/README.md`, "Skills").

`ai-agents/skills/_shared/` is **not a skill** — see `../ai-agents/README.md` for what it
holds. It has no `SKILL.md`, so the harness ignores it as a skill; the review skills reach it
via `../_shared/<file>`, resolved at the installed destination.

Built-in Claude Code skills (`compact`, `deep-research`, `security-review`, `verify`, etc.) are
provided by the harness and do not need to be installed. The portable `code-review` skill
replaces the built-in `/code-review`.

## Agents

`ai-agents/agents/` holds user-scope [subagents](https://code.claude.com/docs/en/subagents) —
each is a single `.md` with YAML frontmatter (`name`, `description`, `tools`, `model`,
`skills`, …) plus a system-prompt body:

```
ai-agents/agents/
  implementer.md   ← one agent = one self-contained file
```

`ai-agents/agents/` is the canonical source. During migration, installers replace only an
existing whole-directory link that points to the historical `ai-agents/shared/agents/` tree;
external links, malformed/dangling unknown links, and real user-owned entries are preserved.

Unlike skills (linked per-subdirectory on Linux), the **whole `agents/` dir is symlinked**
into `~/.claude/agents/` on Linux. Agent definitions are flat files in a dir nothing else
writes to, so a whole-dir link keeps live == repo *and* lets an agent created interactively
via `/agents` (Personal scope) land straight in the repo. On Windows, hearth copies the
folder: an agent made with `/agents` lands only in `~/.claude/agents/`, so copy it here. To
add an agent, drop a `.md` here and re-run `setup.ps1 -Module claude` (Windows) or
`setup.sh -m claude` (Linux).

**Gotcha — bodies are self-contained.** A subagent's markdown body is **not** able to
`@import AGENTS.md` the way `CLAUDE.md` does. The only sanctioned way to share content into an
agent is the `skills:` frontmatter field, which injects the listed skill's `SKILL.md` body at
startup. Any convention an agent needs (TDD, linting, error handling) must be either preloaded
via `skills:` or restated in the body — so restated rules carry a maintenance note to update
them alongside `AGENTS.md`.

Seeded agents:

- **`implementer`**: TDD implementer for PowerShell 7+, C# / .NET 8+ and Azure Bicep
  (Pester or xUnit first, or the offline Bicep gates: build, lint, PSRule, snapshot compare,
  Pester golden fixtures). Preloads the `tdd` and `implementer` skills. Before the first edit
  it reads `~/.claude/skills/tdd/references/<language>.md` and
  `~/.claude/skills/implementer/references/<language>.md`, because a preloaded skill body
  arrives without its folder. `model: inherit`.
- **`powershell-module-architect`** — module *design/review* companion to `implementer`.
  Owns the skeleton (layout, `.psd1`/`.psm1` manifest, public/private split, `src`/`tests`
  structure) and module-health reviews; reports unwritten behaviour (function bodies +
  Pester tests) for the caller to dispatch to `implementer`. No `skills:` preload;
  `model: inherit`.
- **`chief-orchestrator`** — coordination-only agent for large/multi-domain tasks: scouts,
  locks the shared contract (schemas, signatures, non-overlapping file ownership),
  dispatches the specialists above in parallel via the `Agent` tool (nesting depth 1 → 2),
  integrates, and verifies once at the end. Deliberately has **no Write/Edit tools** — every
  file change flows through a dispatched worker. `model: inherit`.
- **`factory-orchestrator`**: runs one approved spec unattended, as its own session
  (`CLAUDE_AUTO_BACKGROUND_TASKS=0 claude --agent factory-orchestrator -p "<spec>"`). It dispatches the builder by risk tier,
  runs the review loop itself with the builder as fixer, escalates a stuck Sonnet builder to Opus once, enforces the spec's time budget, and ends with
  a draft PR or a clean stop recorded in `STATUS.md` and on the issue. `model: opus`, because
  Sonnet orchestrators shortened `code-review` in the eval. Opus orchestrators still bundled
  lenses in later cycles, so the agent's `block-bundled-lenses.ps1` hook denies a subagent that
  carries two. A
  headless run cannot answer prompts, and a `dontAsk` allowlist denies commands with shell
  expansions: on native Windows run it with `--permission-mode auto`; on Linux, macOS or WSL 2,
  with the sandbox on and `autoAllowBashIfSandboxed`. It needs a subagent depth of at least 2
  (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`, default 3). See `evals/afk/`.

## Install

```
.\setup.ps1 -Module claude   # Windows
./setup.sh -m claude         # Linux / WSL
```

**Not tracked** (excluded by design): `.credentials.json`, `history.jsonl`,
`mcp-needs-auth-cache.json`, `stats-cache.json`, per-project state under
`projects/`, and session data.
