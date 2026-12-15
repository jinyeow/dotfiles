# curl

Global config for [curl](https://curl.se) — applied to every curl invocation.

## Files

| File | Installed as |
|---|---|
| `curlrc` | `~/.curlrc` |

## Settings

| Setting | Effect |
|---|---|
| `-L` | Follow redirects |
| `connect-timeout = 30` | Abort if the connection phase takes more than 30 seconds |
| `speed-limit = 1000` + `speed-time = 60` | Abort a transfer that stays under 1000 bytes/s for 60 seconds; a long download at a normal speed still completes |
| `compressed` | Request compressed response and auto-decompress |
| `progress-bar` | Simple `#` progress bar instead of verbose transfer stats |
| `ssl-revoke-best-effort` | Schannel builds only: skip the revocation check when the CRL/OCSP server is unreachable (for example behind a TLS-inspecting proxy). Needs curl 7.70.0 or later; other TLS backends ignore it, older versions warn on every call |
| `retry = 3` | Retry up to 3 times on transient errors (408, 429, 5xx) |
| `retry-delay = 2` | Wait 2 seconds between retries |
| `retry-max-time = 60` | Give up retrying after 60 seconds total |

## What was removed

| Flag | Why removed |
|---|---|
| `-k` | Disabled SSL certificate verification globally — a security risk for all curl calls, including those made by scripts and tools internally |
| `-v` | Verbose output on every request — breaks scripts that parse curl output and floods the terminal |
| `user-agent = "MSIE 9.0..."` | IE9 spoofing causes sites to return degraded or blocked responses; also hides curl's identity which breaks APIs that expect it |
| `http2` | Fails on curl builds without HTTP/2 support, such as the Windows System32 `curl.exe` (Schannel). curl already negotiates HTTP/2 over HTTPS when the build supports it |
| `referer = ";auto"` | Sends the previous URL as the Referer on every redirect, which leaks it to the next host |
| `max-time = 300` | Killed any transfer longer than 5 minutes, including a large download at a normal speed. `speed-limit` and `speed-time` stop only a transfer that stays under 1000 bytes/s |

Pass `-k` or `-v` explicitly on the command line when you actually need them.

## Install

```sh
./setup.ps1 -Module curl   # Windows
./setup.sh  -m curl        # Linux / WSL
```
