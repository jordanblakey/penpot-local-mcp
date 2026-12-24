<#
.SYNOPSIS
    Smart backup for self-hosted Penpot (PostgreSQL DB + uploaded assets volume).
    Tracks DB state and assets state separately:
      - Writes a Postgres dump (.dump) only when files change.
      - Writes an assets tarball (.tar.gz) only when storage_object changes.

.PARAMETER BackupDir
    Destination folder for backups. Defaults to tools\penpot\backups (gitignored).

.PARAMETER KeepCount
    Number of recent DB dumps and assets tarballs to retain. Defaults to 5.

.PARAMETER Force
    Take both a DB and assets backup even if nothing has changed.

.NOTES
    Restore example:
      # 1. Stop frontend/backend/exporter/mcp (leave postgres running):
      docker compose -f tools\penpot\docker-compose.yaml stop penpot-frontend penpot-backend penpot-exporter penpot-mcp
      # 2. Restore Postgres dump:
      cmd /c "docker compose -f tools\penpot\docker-compose.yaml exec -T penpot-postgres pg_restore -U penpot -d penpot --clean --if-exists < penpot_db_YYYY-MM-DD_HHMMSS.dump"
      # 3. Restore latest assets volume tarball:
      cmd /c "docker compose -f tools\penpot\docker-compose.yaml exec -T penpot-backend tar -xzf - -C /opt/data < penpot_assets_YYYY-MM-DD_HHMMSS.tar.gz"
      # 4. Restart stack:
      docker compose -f tools\penpot\docker-compose.yaml up -d
#>
[CmdletBinding()]
param(
    [string]$BackupDir = "",
    [int]$KeepCount = 5,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $BackupDir) {
    $BackupDir = Join-Path $ScriptDir "backups"
}
$ComposeFile = Join-Path $ScriptDir "docker-compose.yaml"
if (-not (Test-Path $ComposeFile)) {
    Write-Error "docker-compose.yaml not found at $ComposeFile"
    exit 1
}

# Locate docker.exe even if not on PATH (e.g., Task Scheduler)
$DockerExe = (Get-Command docker -ErrorAction SilentlyContinue).Source
if (-not $DockerExe) {
    $candidates = @(
        "C:\Program Files\Docker\Docker\resources\bin\docker.exe",
        "$env:LOCALAPPDATA\Programs\Docker\Docker\resources\bin\docker.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $DockerExe = $c; break }
    }
}
if (-not $DockerExe) {
    exit 0
}

# Skip quietly if Docker daemon isn't running
$null = & $DockerExe info 2>&1
if ($LASTEXITCODE -ne 0) {
    exit 0
}

# Skip quietly if penpot-postgres isn't running
$pgState = (& $DockerExe compose -f $ComposeFile ps --status running -q penpot-postgres 2>$null)
if (-not $pgState) {
    exit 0
}

if (-not (Test-Path $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}

# Separate lightweight fingerprints for DB files vs. uploaded assets
$dbQuery = "SELECT count(*) || '|' || coalesce(max(modified_at)::text,'') || '|' || coalesce(max(deleted_at)::text,'') FROM file;"
$assetsQuery = "SELECT count(*) || '|' || coalesce(max(created_at)::text,'') FROM storage_object;"

$dbState = (& $DockerExe compose -f $ComposeFile exec -T penpot-postgres psql -U penpot -d penpot -Atc $dbQuery 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($dbState)) {
    Write-Error "Failed to query Penpot file state."
    exit 1
}
$dbState = $dbState.Trim()

$assetsState = (& $DockerExe compose -f $ComposeFile exec -T penpot-postgres psql -U penpot -d penpot -Atc $assetsQuery 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($assetsState)) {
    Write-Error "Failed to query Penpot storage_object state."
    exit 1
}
$assetsState = $assetsState.Trim()

$DbStateFile = Join-Path $BackupDir ".last_db_state"
$AssetsStateFile = Join-Path $BackupDir ".last_assets_state"
$LegacyStateFile = Join-Path $BackupDir ".last_state"

# Migrate seamlessly from combined .last_state if present
if ((Test-Path $LegacyStateFile) -and (-not (Test-Path $DbStateFile)) -and (-not (Test-Path $AssetsStateFile))) {
    $legacy = (Get-Content -Path $LegacyStateFile -Raw -ErrorAction SilentlyContinue)
    if ($legacy -and $legacy.Contains("::")) {
        $parts = $legacy.Trim() -split "::", 2
        Set-Content -Path $DbStateFile -Value $parts[0] -NoNewline -Encoding UTF8
        Set-Content -Path $AssetsStateFile -Value $parts[1] -NoNewline -Encoding UTF8
    }
    Remove-Item $LegacyStateFile -Force -ErrorAction SilentlyContinue
}

$lastDbState = if (Test-Path $DbStateFile) { (Get-Content -Path $DbStateFile -Raw -ErrorAction SilentlyContinue).Trim() } else { "" }
$lastAssetsState = if (Test-Path $AssetsStateFile) { (Get-Content -Path $AssetsStateFile -Raw -ErrorAction SilentlyContinue).Trim() } else { "" }

$needDb = $Force -or ($dbState -ne $lastDbState)
$needAssets = $Force -or ($assetsState -ne $lastAssetsState)

if (-not $needDb -and -not $needAssets) {
    Write-Host "No Penpot changes detected since last backup; skipping."
    exit 0
}

$Timestamp = Get-Date -Format "yyyy-MM-dd_HHmmss"
$summary = @()

# Use cmd.exe redirection so PowerShell 5.1 does not alter binary stdout streams
if ($needDb) {
    $DbDump = Join-Path $BackupDir "penpot_db_$Timestamp.dump"
    $dbCmd = "`"$DockerExe`" compose -f `"$ComposeFile`" exec -T penpot-postgres pg_dump -U penpot -d penpot -Fc > `"$DbDump`""
    cmd.exe /c $dbCmd
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $DbDump) -or (Get-Item $DbDump).Length -eq 0) {
        Remove-Item $DbDump -ErrorAction SilentlyContinue
        Write-Error "Postgres pg_dump failed."
        exit 1
    }
    Set-Content -Path $DbStateFile -Value $dbState -NoNewline -Encoding UTF8
    $dbSizeMB = [math]::Round((Get-Item $DbDump).Length / 1MB, 2)
    $summary += "DB=${dbSizeMB} MB"
}

if ($needAssets) {
    $backendState = (& $DockerExe compose -f $ComposeFile ps --status running -q penpot-backend 2>$null)
    if ($backendState) {
        $AssetsTar = Join-Path $BackupDir "penpot_assets_$Timestamp.tar.gz"
        $assetsCmd = "`"$DockerExe`" compose -f `"$ComposeFile`" exec -T penpot-backend tar -czf - -C /opt/data assets > `"$AssetsTar`""
        cmd.exe /c $assetsCmd
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $AssetsTar) -or (Get-Item $AssetsTar).Length -eq 0) {
            Remove-Item $AssetsTar -ErrorAction SilentlyContinue
            Write-Error "Assets volume backup failed."
            exit 1
        }
        Set-Content -Path $AssetsStateFile -Value $assetsState -NoNewline -Encoding UTF8
        $assetsSizeMB = [math]::Round((Get-Item $AssetsTar).Length / 1MB, 2)
        $summary += "Assets=${assetsSizeMB} MB"
    } else {
        $summary += "Assets=skipped (backend not running)"
    }
}

# Rotate old backups independently
$oldDumps = Get-ChildItem -Path $BackupDir -Filter "penpot_db_*.dump" | Sort-Object LastWriteTime -Descending | Select-Object -Skip $KeepCount
$oldAssets = Get-ChildItem -Path $BackupDir -Filter "penpot_assets_*.tar.gz" | Sort-Object LastWriteTime -Descending | Select-Object -Skip $KeepCount
foreach ($f in ($oldDumps + $oldAssets)) {
    Remove-Item $f.FullName -Force -ErrorAction SilentlyContinue
}

Write-Host "Backed up Penpot ($Timestamp): $($summary -join ', ')"
exit 0
