# Penpot Local + MCP Stack

Self-hosted, containerized **[Penpot](https://penpot.app/)** paired with the official **Penpot MCP server** — full control over your design platform, AI agent bridge, and data.

## Why Self-Host This?

- **Full Control Over the MCP Server:** Run `penpotapp/mcp` directly alongside Penpot with your own configuration, network rules, and upgrade cadence — no external API caps, token budgets, or third-party AI gateways.
- **Private & Corporate Network Ready:** Deploy completely behind a VPN, firewall, or air-gapped internal network. Design files, uploaded assets, and credentials never leave your infrastructure.
- **Real-Time Collaboration:** Built-in multi-user editing, comments, libraries, and live cursors with PostgreSQL + Valkey powering the full Penpot stack — zero per-seat licensing fees.
- **Fully Containerized:** Reproducible 6-container Docker Compose setup (`frontend`, `backend`, `exporter`, `mcp`, `postgres:15`, `valkey:8.1`) with named persistent volumes.
- **One-Click Desktop App Launcher (Windows):** `launch_penpot.bat` starts Docker Desktop if needed, brings up the stack, waits for health, and opens Penpot in a standalone chromeless app window.
- **Smart Change-Detected Backups & Recovery:** `backup_penpot.ps1` polls Postgres for actual file/asset changes before writing compressed DB dumps (`.dump`) and asset archives (`.tar.gz`), paired with a complete disaster-recovery runbook in [`AGENTS.md`](AGENTS.md).

## Quick Start

1. Install **Docker Desktop** (one-time):
   ```powershell
   winget install Docker.DockerDesktop
   ```
2. Start the stack:
   ```powershell
   .\launch_penpot.bat
   ```
   *(Or headless via `.\bootstrap.ps1` / `docker compose up -d`.)*
3. Open **http://localhost:9001** and create an account (email verification is disabled for local/private use).
4. Enable MCP: **Profile → Account Settings → Integrations → Penpot MCP**, generate a key, and point your MCP client at:
   ```text
   http://localhost:9001/mcp/stream?userToken=<YOUR_MCP_KEY>
   ```
5. Click the **`• MCP`** button inside your open Penpot file tab to attach the active session to the MCP server.

## Included Files

| File | Purpose |
| --- | --- |
| `docker-compose.yaml` | Full 6-container Penpot + MCP stack with persistent named volumes |
| `launch_penpot.bat` | One-click Windows launcher (starts Docker, boots stack, opens standalone app window) |
| `stop_penpot.bat` | Cleanly stops containers without deleting volumes |
| `bootstrap.ps1` | PowerShell helper for starting, stopping, and tailing logs (`-Stop`, `-Logs`) |
| `backup_penpot.ps1` | Change-detected Postgres + `penpot_assets` backup with rolling retention |
| `run_backup_hidden.vbs` | Zero-flash hidden wrapper for scheduling `backup_penpot.ps1` via Windows Task Scheduler |
| `AGENTS.md` | Agent-friendly stack overview, safety rules, and step-by-step restore runbook |
| `penpot.ico` | Multi-size rounded-corner Windows shortcut icon |

## Stop / Logs

```powershell
.\stop_penpot.bat
# or
.\bootstrap.ps1 -Stop
.\bootstrap.ps1 -Logs
```

> **Security Note:** This Compose configuration uses local development defaults (`PENPOT_SECRET_KEY`, `POSTGRES_PASSWORD`, and disabled email verification / secure cookies). If exposing this stack beyond `localhost` or on a shared corporate network, rotate those secrets, restrict registration, and put it behind HTTPS/TLS.
