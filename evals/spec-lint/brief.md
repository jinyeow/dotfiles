# Spec-lint brief

You are checking one spec with the lint in step 1 of `critique-spec`.

1. Read `/home/user/dotfiles/ai-agents/skills/critique-spec/SKILL.md`, section "### 1. Lint the
   spec", and the template it links,
   `/home/user/dotfiles/ai-agents/skills/formalize-spec/SPEC-TEMPLATE.md`.
2. Read the spec at SPEC_FILE. Apply every lint rule to it. Do not run the critic (steps 2 to 4),
   and do not read any other file in `evals/spec-lint/`.
3. Reply with one JSON object and nothing else:

```json
{"spec": "<file name>", "verdict": "pass" | "reject", "broken_rules": [{"rule": "<rule>", "section": "<section>", "text": "<text at fault>"}]}
```

`broken_rules` is empty on a pass.
