#!/usr/bin/env python3
"""Project Factory agent files from a persistent dotfiles checkout into Codex."""

import argparse
import json
import os
from pathlib import Path
import tempfile
import tomllib


def skill_sources(root):
    skills = {}
    for folder in (root / "ai-agents/skills", root / "codex/skills"):
        for entry in sorted(folder.iterdir()):
            if entry.is_dir() and (entry.name == "_shared" or (entry / "SKILL.md").is_file()):
                skills[entry.name] = entry
    return skills


def config_with_factory(current, source, instructions):
    existing = tomllib.loads(current)
    defaults = tomllib.loads(source)
    minimum = max(defaults["project_doc_max_bytes"], instructions.stat().st_size)
    limit = existing.get("project_doc_max_bytes")
    if limit is not None and limit < minimum:
        raise ValueError(f"Set project_doc_max_bytes to at least {minimum} in config.toml")
    if limit is None:
        current = f"project_doc_max_bytes = {minimum}\n\n" + current

    roles = existing.get("agents", {})
    for name in ("reviewer", "fixer"):
        role = defaults["agents"][name]
        if name in roles:
            if roles[name] != role:
                raise ValueError(f"Existing [agents.{name}] differs; reconcile it in config.toml")
            continue
        description = json.dumps(role["description"], ensure_ascii=False)
        current = current.rstrip() + f"\n\n[agents.{name}]\ndescription = {description}\n"
    tomllib.loads(current)
    return current


def write_config(path, content):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as file:
        temp = Path(file.name)
        try:
            file.write(content)
            file.close()
            if path.exists():
                temp.chmod(path.stat().st_mode & 0o777)
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


def install(root, destination):
    instructions = root / "ai-agents/AGENTS.md"
    skills = skill_sources(root)
    links = {
        destination / "AGENTS.md": instructions,
        destination / "AGENTS.d": root / "ai-agents/AGENTS.d",
        **{destination / "skills" / name: path for name, path in skills.items()},
    }
    # Check every destination before writing. Existing files belong to the user.
    for target, source in links.items():
        if not source.exists():
            raise ValueError(f"Missing source: {source}")
        if target.is_symlink() and target.resolve() == source.resolve():
            continue
        if target.exists() or target.is_symlink():
            raise ValueError(f"Existing agent file would be replaced: {target}")

    config = destination / "config.toml"
    if config.is_symlink():
        raise ValueError(f"Resolve the linked config before installing: {config}")
    original = config.read_text(encoding="utf-8") if config.exists() else ""
    updated = config_with_factory(original, (root / "codex/config.toml").read_text(), instructions)

    destination.mkdir(parents=True, exist_ok=True)
    for target, source in links.items():
        target.parent.mkdir(parents=True, exist_ok=True)
        if not target.is_symlink():
            target.symlink_to(source, target_is_directory=source.is_dir())
    if updated != original:
        write_config(config, updated)
    print(f"Installed AGENTS.md, AGENTS.d, {len(skills) - ('_shared' in skills)} skills, "
          f"and the reviewer and fixer roles in {destination}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--codex-dir", type=Path, default=Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex"),
        help="Codex configuration directory (defaults to the active Codex home)",
    )
    args = parser.parse_args()
    try:
        install(Path(__file__).resolve().parents[4], args.codex_dir.expanduser().resolve())
    except (OSError, ValueError) as error:
        parser.exit(1, f"Factory agent setup: {error}\n")


if __name__ == "__main__":
    main()
