# dotfiles

Personal dotfiles for Windows (primary) and Linux/WSL.

Mirrored on Codeberg at <https://codeberg.org/jinyeow/dotfiles>. GitHub is the primary repository; open issues and pull requests there.

## Structure

| Directory | Tool | Platform |
|---|---|---|
| `powershell/` | PowerShell 7 profile + prompt | Windows |
| `nvim/` | Neovim (Lua, 0.12+) | Windows + Linux |
| `git/` | Git config, hooks, ignore | Windows + Linux |
| `vim/` | Vim config (Linux fallback) | Linux |
| `bash/` | Bash config + fzf helpers | Linux / WSL |
| `tig/` | Tig terminal git browser | Windows + Linux |
| `fzf/` | fzf default options + catppuccin theme | Windows + Linux |
| `curl/` | Global curl defaults | Windows + Linux |
| `ripgrep/` | ripgrep config | Windows + Linux |
| `lazygit/` | lazygit config + Catppuccin themes | Windows + Linux |
| `claude/` | Claude Code settings, statusline, hooks, Claude-native skills | Windows + Linux |
| `windowsterminal/` | Windows Terminal settings | Windows |
| `bat/` | bat syntax highlighter config | Windows + Linux |
| `vscode/` | VSCode settings snapshot | Windows |
| `winget/` | winget bootstrap script + package list | Windows |
| `zellij/` | Zellij terminal multiplexer | Windows + Linux |
| `psmux/` | psmux config (native-Windows tmux clone, daily-driver multiplexer) | Windows |
| `yazi/` | Yazi terminal file manager config | Windows |
| `codex/` | Codex CLI config (read-only second-opinion reviewer) | Windows + Linux |
| `eza/` | eza (`ls` replacement) Catppuccin theme | Windows |
| `pi/` | Pi coding agent settings, extensions, and skills | Windows + Linux |
| `herdr/` | Herdr terminal workspace manager for AI coding agents | Windows + Linux |
| `ai-agents/` | Portable agent conventions, skills, and agent definitions | Windows + Linux |
| `tmux/` | tmux config | Linux / WSL |
| `nix/` | Nix/Home Manager (legacy snapshot) | Linux |

Legacy configs (not actively maintained): `vim/`, `config/bspwm/`, `config/rofi/`, `config/sxhkd/`, `config/direnv/`, `config/ranger/`, `i3/`, `mpd/`, `ncmpcpp/`, `postgres/`, `ruby/`, `ctags`, `wgetrc`, `Xresources.d/`, `urxvt/`, `etc/`, `scripts/`.

## Installation

### Windows

```powershell
git clone git@github.com:jinyeow/dotfiles.git $HOME/dotfiles
cd $HOME/dotfiles
.\setup.ps1 -Module all        # install everything
.\setup.ps1 -Module git,nvim   # or pick specific modules
.\setup.ps1 -Module all -DryRun  # preview without changes
```

`setup.ps1` places each module's files with [hearth](https://github.com/jinyeow/hearth): it
runs `hearth apply <module> --backup`, which copies the files that `hearth.jsonc` lists for
that module and keeps a copy of each target it replaces. `-DryRun` runs `hearth plan` instead.
`setup.ps1` does the rest of the install (environment variables, tool installs and generated
files such as Codex's `hooks.json`).

The placed files are copies. Re-run the module after editing one in the repo. A change that a
tool writes to a placed file, such as Claude Code writing `~/.claude/settings.json`, shows as
Drift in `hearth plan` until you copy it back to the repo. To move a machine that an older
`setup.ps1` set up with links and copies, follow
[`docs/hearth-migration.md`](docs/hearth-migration.md).

Available modules: `neovim`, `vim`, `powershell`, `git`, `bash`, `tig`, `tmux`, `zellij`, `psmux`, `yazi`, `curl`, `claude`, `codex`, `pi`, `ai-agents`, `context7`, `fastmail`, `langservers`, `biceptools`, `bicep`, `azurecli`, `azuremcp`, `herdr`, `lazygit`, `windowsterminal`, `bat`, `vscode`, `winget`

`ai-agents` is a composite that runs `claude`, `codex`, and `pi` in sequence (used by `all` instead of listing the three individually); each remains independently invocable on its own.

`biceptools` installs the Bicep language server (`dotnet tool install --global
Azure.Bicep.LangServer`) so `bicep-ls` is on PATH. Like `langservers`, it depends on a toolchain
from the curated winget set (here, the .NET SDK) that the `winget` module only prints the
bootstrap command for — on a bare machine it warns and skips until `winget/packages.ps1` has
actually been run, then a re-run of `setup.ps1` picks it up. It then registers the Bicep MCP
server for Claude Code as the user-scope `bicep` server, run through `dnx` at the version pinned in
`$BicepMcpPackage` (Codex gets the same version from `codex/config.toml`). That needs the .NET 10
SDK for `dnx`; without it the module warns and skips the registration.

`bicep` checks that the standalone Bicep CLI (the compiler, `Microsoft.Bicep` in the winget
list) is on `PATH` and reports its version. It installs nothing: `winget/packages.json` stays
the single install list, and `biceptools` covers the language server. On Linux, `setup.sh -m
bicep` downloads a pinned release into `~/.local/bin` instead.

`azurecli` sets up `az`, which comes from `Microsoft.AzureCLI` in the winget list. It adds the
`azure-devops` extension, which the Azure Boards skills use, and sets
`bicep.use_binary_from_path=true`, so `az` deployments use the standalone `bicep` instead of
`az`'s own private copy. Both settings belong to the active `az` profile, so after `azs <name>`
switches profile, run the module again. When `az` is missing, it warns and points at the winget
list.

`azuremcp` installs the Azure MCP server pinned to a stable release (`dotnet tool install
--global Azure.Mcp --version 3.0.0`) and registers it for Claude Code as the user-scope `azure`
server, started with `--read-only`, a short list of governance namespaces, and telemetry off.
Codex gets the same server from `codex/config.toml`. It has the same .NET SDK dependency as
`biceptools`. It replaces the `azure@claude-plugins-official` plugin, which `claude/settings.json`
now disables (see [`claude/README.md`](claude/README.md#azure-mcp)).

### Linux / WSL

```bash
git clone git@github.com:jinyeow/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh -m all              # install everything
./setup.sh -m git,neovim       # or pick specific modules
./setup.sh -m all --dry-run    # preview without changes
```

Available modules: `neovim`, `vim`, `powershell`, `git`, `bash`, `tig`, `tmux`, `zellij`, `curl`, `claude`, `codex`, `pi`, `ai-agents`, `langservers`, `bicep`, `azurecli`, `herdr`, `lazygit`, `windowsterminal`

`ai-agents` is a composite that runs `claude`, `codex`, and `pi` in sequence (used by `all` instead of listing the three individually); each remains independently invocable on its own.

`bicep` downloads the standalone Bicep CLI, pinned, from the Azure/bicep GitHub release into
`~/.local/bin` (no sudo). It compares the installed binary's version with the pin, and replaces
it only with a download that reports the pinned version. It warns when `~/.local/bin` is not on
`PATH`.

`azurecli` does the same `az` setup as on Windows. It does not install `az`, because Microsoft's
Debian/Ubuntu install needs sudo: when `az` is missing, it prints that command
(`curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash`) instead.

## Requirements

On Windows, install [hearth](https://github.com/jinyeow/hearth#install) and put it on PATH
before running `setup.ps1`. Without it, each module reports that its files were not placed and
does the rest of its work. The `pi` module additionally requires Node.js/npm on PATH if Pi is
not already installed.

On a fresh machine, run the winget bootstrap first to install all tools at once:

```powershell
.\winget\packages.ps1 -DryRun  # preview
.\winget\packages.ps1           # install
```

Or install individually:

| Tool | Purpose | Install |
|---|---|---|
| [delta](https://github.com/dandavison/delta) | Git pager / diff viewer | `winget install dandavison.delta` |
| [fzf](https://github.com/junegunn/fzf) | Fuzzy finder | `winget install junegunn.fzf` |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Fast grep | `winget install BurntSushi.ripgrep.GNU` |
| [bat](https://github.com/sharkdp/bat) | Syntax-highlighted cat | `winget install sharkdp.bat` |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | Smart `cd` | `winget install ajeetdsouza.zoxide` |
| [lazygit](https://github.com/jesseduffield/lazygit) | Terminal git UI | `winget install JesseDuffield.lazygit` |
| [tig](https://jonas.github.io/tig/) | Terminal git browser | `winget install Jonas.Tig` |
| [jujutsu (jj)](https://github.com/jj-vcs/jj) | Git-compatible VCS (prompt-integrated) | `winget install jj-vcs.jj` |
| [Neovim](https://neovim.io) 0.12+ | Editor | `winget install Neovim.Neovim` |

See `fzf/`, `ripgrep/`, `lazygit/`, `tig/`, and `nvim/` for tool-specific `README.md` prerequisites and setup notes; delta, bat, zoxide, and jj have no dedicated config directory in this repo.

## Claude Code skills

Portable skills live in `ai-agents/skills/`; Claude-native skills live in `claude/skills/`, Codex-native variants in `codex/skills/`, and Pi-native variants in `pi/skills/`. Claude projects portable plus Claude-native skills, Codex (Windows and Linux) projects portable plus Codex-native skills, and Pi projects portable plus Pi-native skills. The portable review-support contract at `ai-agents/skills/_shared/` (`code-review`, `refine-until-ready`, `fix-findings`, `pr-review`) is projected with every runtime; `ai-agents/_shared/` holds the hooks' `banned-ai-terms.txt` wordlist and `destructive-git-rules.json`. User-scope agent definitions live under `ai-agents/agents/` and are projected to Claude Code. Installers safely migrate existing whole-directory links from the historical `ai-agents/shared/agents/` path without replacing user-owned entries.

Not sure which one fits? Run `/router` — a manual index that maps these as flows and decision tables. Built-in Claude Code skills (`compact`, `deep-research`, `security-review`, `verify`) are provided by the harness and aren't listed here. The `code-review` skill below replaces the built-in `/code-review`. The `mattpocock/skills` rows are locally owned forks of upstream commit `6f7f783` (2026-11-25), each with its `agents/openai.yaml` Codex metadata. They are not re-synced; [`ai-agents/README.md`](ai-agents/README.md) says how upstream changes are taken. `code-review` is a local skill adapted from upstream's `code-review` at that commit. The customized versions they replaced are at commit `c7a774c`.

The table is written by hand. `tests/agent-skills.Tests.ps1` fails when a skill folder has no row, a row has no folder, or a Claude-, Codex- or Pi-native skill is not marked `local`.

| Skill | Source | Purpose |
|---|---|---|
| `requirements-gathering` | mattpocock/skills (fork of `grilling`, `grill-me` and `grill-with-docs`) | Interview in frontier rounds until the decisions and the spec contract are settled; updates `GLOSSARY.md` and ADRs in a repo |
| `domain-modeling` | mattpocock/skills | Challenge terminology against `GLOSSARY.md`, sharpen fuzzy language, record ADRs |
| `prototype` | mattpocock/skills | Throwaway prototype for a state/logic question or UI exploration |
| `formalize-spec` | mattpocock/skills (fork of `to-spec`) | Turn the conversation into a verifiable spec: objective, baseline, acceptance criteria with commands, door type and risk tier |
| `to-hld` | local | Turn the discussion into a high-level design doc — decisions + mermaid |
| `to-change-plan` | mattpocock/skills (fork of `to-tickets`) | Split a spec into an ordered stack of reviewable slices, tidying apart from behaviour; tickets only when there is no spec |
| `critique-spec` | ayoubben18/ab-method (fork of `critique-plan`) | Lint the spec against the contract, then check the spec and its change plan against the domain model before implementing (trial) |
| `implement` | mattpocock/skills (`implement-spec` folded in) | The single builder: runs a spec's change plan slice by slice, test-first at agreed seams, with gate checks per slice, then review |
| `redraft` | local | Scrap a hacky fix and redo it properly with what the first attempt taught |
| `tdd` | mattpocock/skills | Red-green-refactor TDD loop, with PowerShell, C# and Azure Bicep references (Bicep: offline build, lint, PSRule, snapshot gates) |
| `implementer` | local | Coding rules the `implementer` agent preloads, with PowerShell, C# and Bicep references |
| `code-review` | local (adapted from mattpocock/skills) | Review a diff on Standards, Spec, Bugs and Scope plus lenses picked by what it touches; validates findings, rates likelihood × impact, gives a merge verdict; replaces the built-in `/code-review` |
| `walk-me-through-it` | local | Walk me through a diff like a senior mentoring a junior — pair-programming style, chunk by chunk, concise, open to questions |
| `cross-examine` | local | Explain each piece of a diff to a junior and defend it to its reviewer before the PR |
| `to-pullrequest` | local | Open a GitHub or Azure DevOps PR with a body run through `write` |
| `wrapup` | local | Two-question self-review before clearing or ending a session |
| `retro` | mattpocock/skills | The correction loop: repeated mistakes become checks at the highest layer |
| `setup-factory` | local | Write `docs/agents/` (issue tracker, triage and approval labels, domain docs) for the factory and the engineering skills |
| `triage` | mattpocock/skills | State-machine triage of issues/PRs you didn't create |
| `diagnosing-bugs` | mattpocock/skills | Diagnosis loop for hard bugs and regressions |
| `wayfinder` | mattpocock/skills | Chart a huge, foggy effort as a map of investigation tickets |
| `improve-codebase-architecture` | mattpocock/skills | Find deepening opportunities; consolidate coupling |
| `techdebt` | local | Inventory non-architectural tech debt from existing tool output; hand off to `to-change-plan` |
| `worktree-janitor` | local | Post-merge worktree cleanup — merge/completion or STATUS.md signal, then remove + branch delete |
| `codebase-design` | mattpocock/skills | Deep-module vocabulary for designing a module's shape |
| `prove-it` | local | Diff observed behaviour between the base branch and the current branch |
| `pr-review` | local | Review someone else's GitHub or Azure DevOps PR with `code-review` in others' PR mode; posts back only on your go-ahead |
| `fix-findings` | local | Apply blocking review findings as minimal fixes, one commit per fix-unit |
| `refine-until-ready` | local | Loop code-review and fix-findings until nothing blocking is left, within rails |
| `council` | local | Adversarial panel for a non-diff artifact (idea/design/plan/doc) |
| `prompt-draft` | local | Draft a new prompt against the 12-lever checklist |
| `prompt-lint` | local | Score, critique, and rewrite an existing prompt |
| `azure-boards-organiser` | local | Azure Boards work items — PBIs/Bugs/Tasks, sprint planning |
| `rfc` | local | Draft and create an Azure DevOps Request for Change (RFC) work item |
| `bicep-cost` | local | Monthly retail cost estimate for a Bicep template, or the change between two versions, from `bicep snapshot` and the Azure Retail Prices API |
| `write` | tw93/Waza | De-AI and polish English prose (drafts, READMEs, release notes) |
| `teach` | mattpocock/skills | Learn a concept over multiple sessions (stateful workspace) |
| `wait-what` | mattpocock/skills | Re-pitch something that didn't land, simpler and with the missing context |
| `to-questionnaire` | mattpocock/skills | Turn a decision you can't answer into a questionnaire for someone else |
| `wizard` | mattpocock/skills | Generate a bash wizard that walks a human through steps only they can do |
| `research` | mattpocock/skills | Background-agent primary-source research → a cited Markdown file |
| `mslearn` | microsoft/learn-cli (`microsoft-learn-cli`) | Current Microsoft Learn docs and code samples through the pinned `mslearn` CLI, in every runtime |
| `llmwiki-insights` | local | Turn an LLM-maintained wiki into prioritized findings about its subject |
| `jj` | local | Jujutsu (jj) VCS workflow — Windows/pwsh-native (adapts HotThoughts/jj-skills) |
| `handoff` | mattpocock/skills | Compact the conversation into a handoff doc in the OS temp directory |
| `project-brain` | local | Durable cross-repo initiative knowledge (core/STATUS/ADRs), auto-loaded by a SessionStart hook |
| `setup-home-repo` | local | Set up or adopt a workspace's Home Repo, with an approval gate |
| `agent-staging` | local | Per-workspace drop zone for files between you and your agents |
| `health` | tw93/Waza | Audit the agent setup — config drift, hooks, MCP, skills, memory |
| `refactor-agents-md` | local | Split an AGENTS.md into a minimal root plus linked category files |
| `i-have-adhd` | ayghri/i-have-adhd | Shape replies for a reader with ADHD until "stop adhd mode" |
| `router` | local (adapted from mattpocock/skills `ask-matt`) | Index over every skill, as flows and decision tables; routes a review to `code-review`, `pr-review`, `critique-spec` or `council` |
| `writing-for-agents` | mattpocock/skills | Reference for writing skills, AGENTS.md and CLAUDE.md for agents |
