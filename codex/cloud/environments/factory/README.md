# Factory agent files for Codex Cloud

Keep a checkout of this repo at a stable path on the Cloud machine. In the saved
Codex environment's setup script, fetch the dotfiles revision you want to use,
then run the following as the same user who will run Codex. Python 3.11 or later
is required.

```sh
python3 /workspace/dotfiles/codex/cloud/environments/factory/setup.py
```

The installer links the shared `AGENTS.md` and `AGENTS.d/`, the portable and
Codex-specific skills, and their `_shared` resources into the active Codex
configuration directory. It adds the existing `reviewer` and `fixer` roles
and the document size limit to `config.toml`. Other settings stay in place.
An existing file or role with a conflicting definition stops the install and
prints its location. Re-running from the same checkout is safe. Keep the checkout
available because the installed links point into it.

The installer creates `findings-store/` in the Codex configuration directory
and grants that directory to Codex CLI sessions using `workspace-write`. If
you already configure `sandbox_workspace_write.writable_roots`, add the printed
findings store path alongside your existing entries and rerun setup. A managed
environment still needs to allow writes there in its own permission policy.

Start a fresh Codex session to load the files. The Markdown agents in
`ai-agents/agents/` use Claude Code's agent and hook format. The Codex reviewer
and fixer roles come from `codex/config.toml`. The reviewer description guides
the agent. Use a read-only sandbox when a review needs enforced isolation.

This bootstrap covers the agent files. The existing Codex installer's command
hooks, authentication, and the unattended Factory runner are separate setup.
