# winget

Curated package list for bootstrapping a new Windows machine. Covers dev tools,
editors, terminal utilities, languages, cloud/Azure tooling, containers, and
general utilities, plus a few daily-driver personal apps (communication, cloud
sync). Excludes games, hardware software, system runtimes, and work-specific
tools.

`packages.json` is the only package list. `packages.ps1` reads it and installs
each package from the source the file names; `winget import` takes the same file.

## Usage

### PowerShell script (recommended)

```powershell
# Preview what would be installed
.\winget\packages.ps1 -DryRun

# Install everything
.\winget\packages.ps1
```

For a package that is already installed, winget upgrades it when a newer version
exists, and otherwise reports that no upgrade is available.
If an install fails, the script tries the remaining packages, then lists the
failures and exits with an error.

### winget import (JSON)

```powershell
winget import -i winget\packages.json --ignore-unavailable
```

The `--ignore-unavailable` flag skips any packages not found in the winget
source without failing the whole import.

## Keeping it up to date

When you install a new tool you want on future machines, add
`{ "PackageIdentifier": "<id>" }` to the `Packages` array in `packages.json`, in
alphabetical order. `packages.ps1` picks it up with no change.

To find the correct winget ID for a tool:

```powershell
winget search <tool-name>
```

## What's not included

- **MSIX-only apps** (Ditto, DevToys, EarTrumpet) — install from the Microsoft Store
- **Games & launchers** — Steam, Epic, Battle.net, Riot, etc.
- **Hardware software** — ASUS Armoury, Logitech G HUB, AMD Software, etc.
- **Work-specific tools** — Azure VPN Client, Cosmos DB / Storage Emulator, Webex, Teams, etc.
- **.NET / VC++ runtimes** — installed automatically as dependencies
- **Duplicate SDK versions** — keep only the latest of a given SDK (e.g. .NET SDK 10, not 7/8/9)
- **Secondary browsers** — beyond the curated Firefox + Zen (no Chrome, Edge, etc.)
- **Standalone media players & taggers** — Jellyfin, Sonixd, Mp3tag, etc.
- **Antivirus / security suites** — Bitdefender, etc. (use the OS default)
- **Tools that duplicate a curated CLI** — e.g. Git GUIs (Git Extensions) when lazygit/jj are already in
