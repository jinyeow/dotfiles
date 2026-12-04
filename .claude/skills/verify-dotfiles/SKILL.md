---
name: verify-dotfiles
description: Verify a change to this dotfiles repo by running its CI checks locally (Pester shards, Neovim startup, stylua, shellcheck, PSScriptAnalyzer, setup.sh smokes) and reading the feature map of which check covers which area. Use before claiming a change in this repo works, when choosing which tests prove a change, or when a CI job fails and needs reproducing.
---

Read and follow `.agents/skills/verify-dotfiles/SKILL.md`. That folder holds the skill and its `verify.ps1` for every runtime; Claude Code loads project skills only from `.claude/skills/`, so this file points there.
