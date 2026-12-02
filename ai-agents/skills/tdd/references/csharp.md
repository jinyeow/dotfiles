# C# / .NET: xUnit mechanics

## Red signal

1. **RED**: write or adjust ONE xUnit test for the next behaviour. Run it focused
   (`dotnet test --filter "FullyQualifiedName~<TestClass>.<TestName>"`) and confirm it
   FAILS for the right reason (assertion failure, not a compile error unless the API
   doesn't exist yet; then the compile error IS the red).

## xUnit assertion discipline

These points map result-driven testing onto .NET: assert on what the code returns, and
check invocations only when nothing in the result shows the behaviour.

- Assert on the returned **result/state** whenever the behaviour is observable in the
  method's contract.
- Mock **every** external boundary (HTTP, database, Azure SDK, clock) so a unit test is
  deterministic and offline; use the repo's existing mocking library (NSubstitute, Moq, or
  hand-rolled fakes); don't introduce a new one. Have a boundary mock **echo its inputs
  into its return** so the result proves the right data was wired through without spying.
- Use invocation verification (`Received()` / `Verify()`) ONLY for behaviour not visible in
  the return: side effects with no return value, and boundary arguments passed to an
  external call where wrong args are a real bug.
- Never both return a value from a mock AND verify its invocation for the same behaviour;
  assert the result instead.
- Prefer real in-memory implementations over mocks where cheap (e.g. `TestServer` /
  `WebApplicationFactory` for ASP.NET Core endpoints).
