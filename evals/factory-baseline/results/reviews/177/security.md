# Security lens (177, Opus): 5 introduced, all blocking by severity
Sec1 HIGH: quoted arg of bash -c / sh -c / eval / pwsh -c deleted by scrub, wrapped destructive git runs unchecked (base blocked).
Sec2 MED: double-quote pass before single-quote pass pairs quotes the shell never pairs: echo '"'; git reset --hard; echo '"' passes.
Sec3 HIGH: clean rule -[a-z]*f misses -Xdf / -dXf (base used [a-zA-Z]).
Sec4 HIGH: plain git push no longer gated; Pi has no approval prompt; Codex still blocks all pushes; issue did not ask for it.
Sec5 MED: git push origin +main, --mirror, --delete, origin :main allowed.
Pre-existing: same gaps in claude hook; line continuation (git reset \<newline>--hard) missed; checkout -- . / restore --worktree . missed.
