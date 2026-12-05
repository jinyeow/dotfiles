# Tests lens (143): no blocking
T1 introduced HIGH/LOW: tests skip on Windows and CI (no nvim) so never run in the author env or CI.
T2 introduced LOW: positive tests assert only process start, not client attach or languageId.
T3 introduced LOW, no fix required: absent-server test checks absences only.
