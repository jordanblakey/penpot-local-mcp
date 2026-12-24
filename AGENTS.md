# Penpot Local Stack — Agent Guidelines & Recovery Runbook

## Overview
This folder contains the self-hosted **Penpot + official MCP server** stack used for Fever Pitch marketing assets (`http://localhost:9001`).

### Files in `tools/penpot/`
- `docker-compose.yaml` — Docker Compose stack (`fever-pitch-penpot-*`, 6 containers).
- `launch_penpot.bat` — Starts Docker Desktop (if needed), brings up the stack, waits for `localhost:9001`, and opens Penpot in a standalone chromeless Chrome/Edge app window.
- `stop_penpot.bat` — Stops the containers cleanly (without deleting volumes).
- `penpot.ico` / `Penpot.lnk` — Rounded-corner icon and launcher shortcut.
- `backup_penpot.ps1` — Change-detected backup script (Postgres DB + `penpot_assets` volume).
- `backups/` — Gitignored local backup archive (`.dump`, `.tar.gz`, `.last_state`).
- `bootstrap.ps1` — Initial stack bootstrap helper.

### Persistent Docker Volumes
- `fever-pitch-penpot_penpot_postgres_v15` → `/var/lib/postgresql/data` (accounts, files, layers, version checkpoints, metadata).
- `fever-pitch-penpot_penpot_assets` → `/opt/data/assets` (all uploaded bitmap images/artwork; `PENPOT_ASSETS_STORAGE_BACKEND=assets-fs`).

> **SAFETY RULE:** Never run `docker compose down -v` or delete these named volumes unless explicitly asked by the user after verifying a fresh backup exists.

## Automated Backups
- **Windows Scheduled Task:** `FeverPitch-Penpot-Backup`
- **Cadence:** Runs completely hidden (via `wscript.exe` + `run_backup_hidden.vbs`, zero console flash) every **5 minutes** (`StartWhenAvailable` enabled).
- **Behavior:**
  - Exits quietly (`0`) if Docker Desktop or `penpot-postgres` is not running.
  - Tracks **DB state** and **assets state** separately (`.last_db_state` and `.last_assets_state`):
    - Writes `penpot_db_YYYY-MM-DD_HHmmss.dump` (`pg_dump -Fc`) only when `file` count / `max(modified_at)` / `max(deleted_at)` changes.
    - Writes `penpot_assets_YYYY-MM-DD_HHmmss.tar.gz` (`/opt/data/assets`) only when `storage_object` count / `max(created_at)` changes.
  - If unchanged, skips without writing any files.
  - Retains the **5 most recent** DB dumps and **5 most recent** assets tarballs independently and prunes older ones.
- **Note:** `docker` may not be on the default PowerShell `PATH`. Fallback path:
  `C:\Program Files\Docker\Docker\resources\bin\docker.exe`

## Off-Site Cloud Backup (Google Drive — Optional)
- **Drive Folder:** `<YOUR_DRIVE_BACKUP_FOLDER>`
- **Folder ID:** `<YOUR_DRIVE_FOLDER_ID>`
- **Syncing:** Use the Antigravity `gdrive` plugin CLI (`gdrive mutate upload <file> --parent <YOUR_DRIVE_FOLDER_ID>`) to push any new `.dump` / `.tar.gz` files from `backups/` not already listed in Drive.
- **Total-loss restore (new PC):**
  1. Clone the repo (`docker-compose.yaml`, `launch_penpot.bat`, `backup_penpot.ps1`, `AGENTS.md`).
  2. Download the latest `penpot_db_*.dump` and `penpot_assets_*.tar.gz` from your cloud backup folder into `backups/`.
  3. Follow the Disaster Recovery steps below.

## Disaster Recovery — Restoring from Backup

When the user reports lost/corrupted Penpot files or wiped Docker volumes, follow these steps carefully:

### 1. Identify the backup pair to restore
List available backups (most recent first):
```powershell
Get-ChildItem 'tools\penpot\backups' -File | Sort-Object LastWriteTime -Descending | Select-Object Name, Length, LastWriteTime
```
Pick the matching timestamp pair:
- `penpot_db_<TIMESTAMP>.dump`
- `penpot_assets_<TIMESTAMP>.tar.gz`

Confirm with the user which timestamp to restore if there is any ambiguity.

### 2. Ensure Postgres (and Backend for assets) are running
```powershell
$docker = 'C:\Program Files\Docker\Docker\resources\bin\docker.exe'
& $docker compose -f 'tools\penpot\docker-compose.yaml' up -d penpot-postgres penpot-valkey penpot-backend
```
Wait until `penpot-postgres` is healthy:
```powershell
& $docker compose -f 'tools\penpot\docker-compose.yaml' ps
```

### 3. Stop active app containers that write to DB/assets
Leave `penpot-postgres` and `penpot-backend` running only for the restore commands (stop frontend, exporter, and mcp first so nothing mutates state mid-restore):
```powershell
& $docker compose -f 'tools\penpot\docker-compose.yaml' stop penpot-frontend penpot-exporter penpot-mcp
```

### 4. Verify dump integrity before overwriting anything
```powershell
$dump = '<REPO_DIR>\backups\penpot_db_<TIMESTAMP>.dump'
cmd.exe /c "`"C:\Program Files\Docker\Docker\resources\bin\docker.exe`" compose -f `"tools\penpot\docker-compose.yaml`" exec -T penpot-postgres pg_restore --list < `"$dump`" > nul"
if ($LASTEXITCODE -ne 0) { throw "Backup dump failed integrity check! Abort." }
```

### 5. Restore PostgreSQL database
Use `cmd.exe /c` redirection so PowerShell 5.1 does not corrupt binary stdin:
```powershell
& $docker compose -f 'tools\penpot\docker-compose.yaml' stop penpot-backend
cmd.exe /c "`"C:\Program Files\Docker\Docker\resources\bin\docker.exe`" compose -f `"tools\penpot\docker-compose.yaml`" exec -T penpot-postgres pg_restore -U penpot -d penpot --clean --if-exists < `"$dump`""
```
*(Minor `NOTICE`/`WARNING` messages about dropping non-existent objects during `--clean --if-exists` on a fresh DB are normal; inspect for fatal errors.)*

### 6. Restore uploaded assets volume (`/opt/data/assets`)
Start `penpot-backend` briefly so it mounts `penpot_assets`, clear old assets only after verifying the tarball, then extract:
```powershell
$assets = '<REPO_DIR>\backups\penpot_assets_<TIMESTAMP>.tar.gz'
& $docker compose -f 'tools\penpot\docker-compose.yaml' up -d penpot-backend
cmd.exe /c "`"C:\Program Files\Docker\Docker\resources\bin\docker.exe`" compose -f `"tools\penpot\docker-compose.yaml`" exec -T penpot-backend sh -c `"rm -rf /opt/data/assets/* && tar -xzf - -C /opt/data`" < `"$assets`""
```

### 7. Bring the full stack back up & verify
```powershell
& $docker compose -f 'tools\penpot\docker-compose.yaml' up -d
& $docker compose -f 'tools\penpot\docker-compose.yaml' exec -T penpot-postgres psql -U penpot -d penpot -Atc "SELECT id, name, modified_at FROM file WHERE deleted_at IS NULL;"
```
- Confirm `http://localhost:9001` opens cleanly and both design files **and** embedded images render.
- Reminder: after reopening Penpot, click the **`• MCP`** button in the UI once to re-attach the browser session to `penpot-mcp`.
- Never print or echo the user's Penpot `userToken` in chat or logs.
