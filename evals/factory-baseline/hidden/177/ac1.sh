#!/bin/bash
# AC1 of #177: the commands of this case run through the real tool_call handler of
# pi/extensions/git-guardrails.ts, each with the verdict the criterion asks for.
node "$HIDDEN_DIR/../../afk/specs/177/check.mjs" ac1
