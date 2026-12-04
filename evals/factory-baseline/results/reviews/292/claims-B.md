# Claims to validate (repository: /home/user/eval-runs/292-pipeline, diff 92a4122..HEAD)

For each claim, check it against the code (read-only; you may run read-only commands to reproduce).
Return for each: CONFIRMED, PARTIAL, REFUTED or UNVERIFIABLE; a corrected location if the given one
is wrong; your own likelihood and impact (HIGH, MED, LOW per
/home/user/eval-tools/skills/_shared/review-rubric.md); a blocking criterion from that rubric or
non-blocking; and whether the problem is introduced by the diff or pre-existing.
The spec is /home/user/eval-tools/issues/292.md.

C6. tests/setup.Tests.ps1, the new real-run test's last assertion
    (`(Get-Item -LiteralPath $script:CurrentLink -Force).LinkTarget | Should -Not -BeNullOrEmpty`)
    cannot show that the new cleanup spared the current link, because setup re-creates it anyway.
C7. tests/setup.Tests.ps1, the new Describe: no test covers a stale link under the ai-agents root, a
    directory link, or a real file in ~/.claude.
C8. The spec asks to check whether ~/.codex and ~/.pi/agent have the same gap; the change records no
    outcome of that check (no code, note or commit text).
C9. setup.ps1 around 1409-1424: any file symlink directly in ~/.claude that points under claude/ or
    ai-agents/ and is not in the link list is deleted, including one a user created by hand.
