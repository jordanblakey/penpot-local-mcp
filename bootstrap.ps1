# Bootstrap local self-hosted Penpot + MCP server for Fever Pitch marketing assets
param(
    [switch]$Stop,
    [switch]$Logs
)

$ErrorActionPreference = "Stop"
$ComposeFile = Join-Path $PSScriptRoot "docker-compose.yaml"

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Host "Docker is not installed yet." -ForegroundColor Yellow
    Write-Host "Install Docker Desktop via winget:" -ForegroundColor Cyan
    Write-Host "  winget install Docker.DockerDesktop"
    Write-Host "Then restart your terminal, start Docker Desktop, and re-run:"
    Write-Host "  .\tools\penpot\bootstrap.ps1"
    exit 1
}

try {
    docker info | Out-Null
} catch {
    Write-Host "Docker Desktop is installed but not running. Start Docker Desktop and re-run." -ForegroundColor Yellow
    exit 1
}

if ($Stop) {
    docker compose -f $ComposeFile down
    exit $LASTEXITCODE
}

if ($Logs) {
    docker compose -f $ComposeFile logs -f
    exit $LASTEXITCODE
}

Write-Host "Starting local Penpot + MCP stack..." -ForegroundColor Cyan
docker compose -f $ComposeFile up -d
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Waiting for Penpot UI at http://localhost:9001 ..." -ForegroundColor Cyan
$ready = $false
for ($i = 0; $i -lt 40; $i++) {
    try {
        $resp = Invoke-WebRequest -Uri "http://localhost:9001" -UseBasicParsing -TimeoutSec 3
        if ($resp.StatusCode -ge 200 -and $resp.StatusCode -lt 400) {
            $ready = $true
            break
        }
    } catch {
        Start-Sleep -Seconds 2
    }
}

if ($ready) {
    Write-Host "`nPenpot is live at http://localhost:9001" -ForegroundColor Green
    Write-Host "Next steps to enable MCP:" -ForegroundColor Cyan
    Write-Host "  1. Open http://localhost:9001 and create your local account (no email needed)."
    Write-Host "  2. Go to Your Account -> Integrations -> MCP Server -> Enable and copy your token."
    Write-Host "  3. Add this MCP endpoint to your IDE/agent config:"
    Write-Host "     http://localhost:9001/mcp/stream?userToken=<YOUR_TOKEN>"
    Write-Host "`nVector source files ready to import in: marketing/designs/" -ForegroundColor Cyan
} else {
    Write-Host "Penpot is still booting. Check logs with: .\tools\penpot\bootstrap.ps1 -Logs" -ForegroundColor Yellow
}
