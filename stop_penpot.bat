@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
set "COMPOSE_FILE=%SCRIPT_DIR%docker-compose.yaml"

set "DOCKER_EXE=docker"
where docker >nul 2>&1
if errorlevel 1 (
    if exist "C:\Program Files\Docker\Docker\resources\bin\docker.exe" (
        set "DOCKER_EXE=C:\Program Files\Docker\Docker\resources\bin\docker.exe"
    ) else if exist "%LOCALAPPDATA%\Programs\Docker\Docker\resources\bin\docker.exe" (
        set "DOCKER_EXE=%LOCALAPPDATA%\Programs\Docker\Docker\resources\bin\docker.exe"
    ) else (
        echo Docker Desktop was not found.
        pause
        exit /b 1
    )
)

echo Stopping local Penpot + MCP stack (preserving all volumes/designs)...
"%DOCKER_EXE%" compose -f "%COMPOSE_FILE%" down
pause
