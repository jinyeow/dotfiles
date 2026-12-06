# Default cloud environment

This folder records the `Default` Claude Code cloud environment so it can be rebuilt. It is the
account's default environment, with the hosts below added to it. The environment's own settings
are what run: change them in the environment menu in the session's title bar (Edit), then update
this folder to match. It has no setup script and no variables.

Every repository's sessions can use it, so keep what only one repository needs in that
repository's own environment.

## Network

Access is limited. Package registries and MCP servers are reachable. These hosts are also allowed:

| Host | Kind |
|---|---|
| `builds.dotnet.microsoft.com`, `dotnetcli.azureedge.net`, `dotnetcli.blob.core.windows.net`, `aka.ms` | .NET SDK downloads |
| `docs.github.com`, `techcommunity.microsoft.com`, `prices.azure.com` | Documentation and Azure pricing |
| `karpathy.bearblog.dev`, `bcherny.github.io`, `flaviocopes.com`, `70ki8suda.com` | Blogs |
| `reddit.com`, `*.reddit.com`, `public.api.bsky.app`, `x.com` | Social sites |

A wildcard host such as `*.reddit.com` can only be added in the environment settings. Because of
it, a running session cannot move onto this environment, so start a new session on it instead.
