# Local Penpot + MCP Pipeline

Zero subscriptions, zero rate limits, version-controlled in this repo.

## Quick Start

1. Install Docker Desktop (one-time):
   ```powershell
   winget install Docker.DockerDesktop
   ```
2. Start Penpot + MCP:
   ```powershell
   .\tools\penpot\bootstrap.ps1
   ```
3. Open **http://localhost:9001** and create a local account (email verification is disabled).
4. Enable MCP: **Your Account -> Integrations -> MCP Server -> Enable** and copy your `userToken`.
5. Point your MCP client at:
   ```text
   http://localhost:9001/mcp/stream?userToken=<YOUR_TOKEN>
   ```

## Stop / Logs

```powershell
.\tools\penpot\bootstrap.ps1 -Stop
.\tools\penpot\bootstrap.ps1 -Logs
```

## Version-Controlling Design Files

- Clean vector source assets live in `marketing/designs/` (git-tracked, `.gdignore`d so Godot ignores them):
  - `fever_pitch_app_icon.svg` — Deep Violet `#382163` + conforming 3-band flame shell + `32°` pill
  - `fever_pitch_wordmark.svg` — Straight-line-coerced 5-path `FEVER PITCH` wordmark
- Periodically export your Penpot project as **`.penpot`** into `marketing/designs/` so the full multi-board design file stays committed alongside the game repo.
