#!/bin/bash
# setup.sh: rebuild the harness layout that the scripts and prompts name by absolute path
# (/home/user/eval-tools and /home/user/eval-runs) from this folder and the repo's own agent
# configuration. Run it from a full-history clone at /home/user/dotfiles.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
tools=/home/user/eval-tools

if [ "$(git -C "$repo" rev-parse --is-shallow-repository)" = true ]; then
    git -C "$repo" fetch -q --unshallow origin
fi

mkdir -p "$tools/skills" "$tools/agents" "$tools/verify-dotfiles" /home/user/eval-runs/grades
cp "$here"/*.sh "$here"/*.md "$here"/*.jq "$here/issues.tsv" "$tools/"
cp -r "$here/issues" "$here/ac" "$tools/"

# The pipeline arm reads the current pipeline's definitions from these copies.
cp "$repo/ai-agents/AGENTS.md" "$tools/AGENTS.md"
for skill in _shared code-review fix-findings implement implementer refine-until-ready tdd to-change-plan; do
    rm -rf "${tools:?}/skills/$skill"
    cp -r "$repo/ai-agents/skills/$skill" "$tools/skills/"
done
for agent in chief-orchestrator implementer powershell-module-architect; do
    cp "$repo/ai-agents/agents/$agent.md" "$tools/agents/"
done

# Every sandbox gets this verify skill; the patch adds a Pester fallback for snapshots older
# than the shard script.
find "$repo/.agents/skills/verify-dotfiles" -maxdepth 1 -type f -exec cp {} "$tools/verify-dotfiles/" \;
patch -s "$tools/verify-dotfiles/verify.ps1" < "$here/verify-fallback.patch"

echo "Harness ready in $tools; runs go to /home/user/eval-runs."
