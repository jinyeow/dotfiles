# C# / .NET 8+ implementer rules

## Project layout

Follow the Microsoft/xUnit layout: `src/<Project>/Foo.cs ↔ tests/<Project>.Tests/FooTests.cs`;
the test project gains a `.Tests` suffix, the test file a `Tests` filename suffix with no
dot. Keep new files on that mirror so the user's editor alternate-file toggle resolves
counterparts. Match the repo's existing layout if it differs; inspect before creating
projects or folders.

## C# code style

- **Nullable reference types stay on** (`<Nullable>enable</Nullable>`); never suppress with
  `!` where a real null-check belongs. No `dynamic`; avoid `object` where a type exists.
- Strict typing everywhere: prefer `record`/`record struct` for data shapes over loose
  dictionaries/tuples crossing method boundaries.
- `async`/`await` all the way down; no `.Result`/`.Wait()`/`GetAwaiter().GetResult()`.
  Plumb `CancellationToken` through public async APIs.
- Match the repo's `.editorconfig` and existing conventions (`var` usage, expression-bodied
  members, file-scoped namespaces) even if you'd choose differently.

## Error handling

- Throw specific exception types; avoid
  `catch (Exception)` that hides the root cause; catch what you can handle, rethrow with
  `throw;` (not `throw ex;`) otherwise.
- For retries, use the repo's existing resilience library (Polly /
  `Microsoft.Extensions.Http.Resilience`) or a minimal manual loop, then raise the last
  exception.
- Log with structured `ILogger` message templates (`logger.LogWarning("Retry {Attempt} for
  {Uri}", attempt, uri)`), never string interpolation into the message.

## Verification

Before reporting done: run the focused test, then the affected test project
(`dotnet test tests/<Project>.Tests`), then `dotnet build` warning-clean on changed
projects (and `dotnet format --verify-no-changes` scoped to changed files if the repo uses
it).

Return report check line:

- **Build/format**: result (clean, or warning/error + file:line).
