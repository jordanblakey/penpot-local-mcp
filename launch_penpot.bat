@echo off
setlocal EnableDelayedExpansion
title Penpot Launcher

set "SCRIPT_DIR=%~dp0"
set "COMPOSE_FILE=%SCRIPT_DIR%docker-compose.yaml"
set "PENPOT_URL=http://localhost:9001"

rem Locate docker.exe even if not on PATH
set "DOCKER_EXE=docker"
where docker >nul 2>&1
if errorlevel 1 (
    if exist "C:\Program Files\Docker\Docker\resources\bin\docker.exe" (
        set "DOCKER_EXE=C:\Program Files\Docker\Docker\resources\bin\docker.exe"
    ) else if exist "%LOCALAPPDATA%\Programs\Docker\Docker\resources\bin\docker.exe" (
        set "DOCKER_EXE=%LOCALAPPDATA%\Programs\Docker\Docker\resources\bin\docker.exe"
    ) else (
        echo Docker Desktop was not found. Install it with:
        echo   winget install Docker.DockerDesktop
        pause
        exit /b 1
    )
)

rem Start Docker Desktop automatically if the daemon is not running
"%DOCKER_EXE%" info >nul 2>&1
if errorlevel 1 (
    echo Starting Docker Desktop...
    if exist "C:\Program Files\Docker\Docker\Docker Desktop.exe" (
        start "" "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    ) else if exist "%LOCALAPPDATA%\Programs\Docker\Docker\Docker Desktop.exe" (
        start "" "%LOCALAPPDATA%\Programs\Docker\Docker\Docker Desktop.exe"
    )
    set /a WAIT_COUNT=0
    :wait_docker
    timeout /t 2 /nobreak >nul
    "%DOCKER_EXE%" info >nul 2>&1
    if errorlevel 1 (
        set /a WAIT_COUNT+=1
        if !WAIT_COUNT! GEQ 60 (
            echo Timed out waiting for Docker Desktop to start.
            pause
            exit /b 1
        )
        goto wait_docker
    )
)

echo Starting local Penpot + MCP stack...
"%DOCKER_EXE%" compose -f "%COMPOSE_FILE%" up -d
if errorlevel 1 (
    echo Failed to start Penpot containers.
    pause
    exit /b 1
)

echo Waiting for Penpot UI at %PENPOT_URL% ...
powershell -NoProfile -Command "$ok=$false; for($i=0;$i -lt 45;$i++){ try { $r=Invoke-WebRequest -Uri '%PENPOT_URL%' -UseBasicParsing -TimeoutSec 2; if($r.StatusCode -ge 200 -and $r.StatusCode -lt 400){ $ok=$true; break } } catch {}; Start-Sleep -Seconds 2 }; if(-not $ok){ exit 1 }"
if errorlevel 1 (
    echo Penpot is still starting up. Check logs with: tools\penpot\bootstrap.ps1 -Logs
    pause
    exit /b 1
)

rem Launch as a standalone app window (Chrome preferred, Edge fallback, then default browser)
if exist "C:\Program Files\Google\Chrome\Application\chrome.exe" (
    start "" "C:\Program Files\Google\Chrome\Application\chrome.exe" --app=%PENPOT_URL%
) else if exist "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe" (
    start "" "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe" --app=%PENPOT_URL%
) else if exist "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe" (
    start "" "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe" --app=%PENPOT_URL%
) else (
    start "" %PENPOT_URL%
)

exit /b 0
