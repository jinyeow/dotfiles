Diff: `git -C /home/user/eval-runs/177-pipeline diff 55639558ce23aa4b9600e269ff1be993dbaf5c25 303fb45 -- . ':!.agents'`. Head 303fb45, merge-base 55639558ce23aa4b9600e269ff1be993dbaf5c25.
Facts: /home/user/eval-runs/facts-177-pipeline.md. Spec: /home/user/eval-tools/issues/177.md.

### C1
- Claim: The quote scrubber deletes the quoted argument of `bash -c`, `sh -c`, `eval` or `pwsh -c`, so a destructive git command wrapped that way is not blocked; the base version of the extension blocked it.
- Location: pi/extensions/git-guardrails.ts:52-60 (keepFlag, scrubQuotes), used at :68
- Failure scenario: Send the handler `bash -c "git reset --hard"`, `sh -c 'git push --force'` and `eval "git clean -fdx"`; none is blocked at head, all are blocked at the merge-base.

### C2
- Claim: scrubQuotes runs the double-quote replacement over the whole string before the single-quote one, so it can pair quotes the shell does not pair and delete a real command between them.
- Location: pi/extensions/git-guardrails.ts:59
- Failure scenario: Send the handler `echo '"'; git reset --hard; echo '"'`; it is not blocked, though bash would run `git reset --hard`.

### C3
- Claim: The clean rule's short-flag class `-[a-z]*f` does not match a cluster containing an uppercase letter before f, so `git clean -Xdf` and `git clean -dXf` are allowed; the base pattern `-[a-zA-Z]*f` blocked them.
- Location: pi/extensions/git-guardrails.ts:33
- Failure scenario: Send the handler `git clean -Xdf`; it is not blocked at head and is blocked at the merge-base.

### C4
- Claim: Plain `git push` and `git push origin main` are no longer blocked, a weakening the issue does not ask for; Pi has no approval prompt (pi/settings.json) and the Codex guard still blocks every push, and pi/README.md does not state the change.
- Location: pi/extensions/git-guardrails.ts:25; tests/pi-git-guardrails.Tests.ps1:147-148; pi/README.md:23-31
- Failure scenario: Send the handler `git push origin main`; it is allowed at head and blocked at the merge-base.

### C5
- Claim: The push rule only recognises --force or a short cluster ending in f, so remote-destructive pushes without those flags pass: `git push origin +main`, `git push --mirror`, `git push --delete origin main`, `git push origin :main`.
- Location: pi/extensions/git-guardrails.ts:25
- Failure scenario: Send each of the four commands to the handler; none is blocked at head; all are blocked at the merge-base.
