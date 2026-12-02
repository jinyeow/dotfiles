# PowerShell: Pester mechanics

## Red signal

1. **RED**: write or adjust ONE Pester test for the next behaviour. Run it
   (`Invoke-Pester -Path <file>`) and confirm it FAILS for the right reason.

## Pester assertion discipline

These points map result-driven testing onto Pester: assert on what the code returns, and
check invocations only when nothing in the result shows the behaviour.

- Assert on the returned **result/state** whenever the behaviour is observable in the
  function's contract.
- Mock **every** Az/Graph/REST boundary call so a unit test is deterministic, offline, and
  never mutates a live tenant; reserve real boundaries for integration tests. Have a boundary
  mock **echo its inputs into its return** so the result proves the right data was wired
  through without spying.
- Use mock-invocation verification (`Should -Invoke` / `Assert-MockCalled`) ONLY for
  behaviour not visible in the return: side effects with no return value, `-WhatIf`/no-op
  guarantees, and boundary parameters passed to an external command where wrong args are a
  real bug.
- Never both return a value from a mock AND verify its invocation for the same behaviour;
  assert the result instead.
