@echo off
setlocal EnableExtensions
title VIctory - 6 GB / 16 GB edition
cd /d "%~dp0"

rem ===========================================================================
rem   VICTORY.BAT - the only file you need to double-click.
rem
rem     VICTORY.BAT            update, build if needed, then start
rem     VICTORY.BAT ccs03      the CCS03 fork instead of VIctory-NVIDIA
rem     VICTORY.BAT build      rebuild even if victory.exe is already there
rem     VICTORY.BAT repair     put the edit tables back
rem     VICTORY.BAT logs       open the log folder
rem ===========================================================================

set "TARGET=nvidia"
set "ACTION=auto"
if /i "%~1"=="ccs03"  set "TARGET=ccs03"
if /i "%~1"=="nvidia" set "TARGET=nvidia"
if /i "%~1"=="build"  set "ACTION=build"
if /i "%~1"=="repair" set "ACTION=repair"
if /i "%~1"=="logs"   set "ACTION=logs"
if /i "%~1"=="help"   set "ACTION=help"

if "%ACTION%"=="help" (
  echo.
  echo   VICTORY.BAT            update, build if needed, then start the game
  echo   VICTORY.BAT ccs03      the CCS03 fork instead of VIctory-NVIDIA
  echo   VICTORY.BAT build      rebuild even if victory.exe already exists
  echo   VICTORY.BAT repair     restore the edit tables
  echo   VICTORY.BAT logs       open the log folder
  echo.
  pause
  exit /b 0
)

if "%ACTION%"=="logs" (
  if exist "%~dp0harness\data" (
    start "" "%~dp0harness\data"
  ) else (
    echo   No logs yet - they appear in harness\data after the first run.
    pause
  )
  exit /b 0
)

rem  Two separate lines on purpose: inside one ( ) block, %ERRORLEVEL% would be
rem  expanded when the block is parsed, i.e. before the call runs.
if "%ACTION%"=="repair" call "%~dp0harness\REPAIR-TABLES.bat"
if "%ACTION%"=="repair" exit /b %ERRORLEVEL%

echo.
echo   ================================================================
echo     VIctory  6 GB / 16 GB edition        target: %TARGET%
echo   ================================================================
echo.

rem ---- 1. update ----------------------------------------------------------
if exist "%~dp0.git\" (
  echo   1/3  updating from GitHub...
  git -C "%~dp0." pull --ff-only --quiet >nul 2>&1
  if errorlevel 1 echo        ^(skipped: offline, or you have local changes^)
) else (
  echo   1/3  not a git folder - skipping the update
)

rem ---- 2. build, only if there is nothing to run ---------------------------
set "EXE=%~dp0harness\setup\%TARGET%-6gb\victory.exe"
set "NEED=0"
if not exist "%EXE%" set "NEED=1"
if "%ACTION%"=="build" set "NEED=1"

if "%NEED%"=="1" (
  echo   2/3  building - the first time takes 20-60 minutes.
  echo        The window is not frozen. Leave it alone.
  echo.
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0harness\build-6gb.ps1" -Target %TARGET% -Measured -Lto -Install
  if errorlevel 1 (
    echo.
    echo   ================================================================
    echo     BUILD FAILED - nothing was installed.
    echo   ================================================================
    echo.
    echo    If the message above mentions the patch table, run:
    echo        VICTORY.BAT repair
    echo    and then this file again.
    echo    Anything else: copy the last screen into the chat.
    echo.
    pause
    exit /b 1
  )
) else (
  echo   2/3  already built: harness\setup\%TARGET%-6gb\victory.exe
)

rem ---- 3. start ------------------------------------------------------------
echo   3/3  starting the launcher...
echo.
echo   ----------------------------------------------------------------
echo     program  harness\setup\%TARGET%-6gb\victory.exe
echo     logs     harness\data
echo     reading  docs
echo   ----------------------------------------------------------------
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0harness\launcher.ps1"
if errorlevel 1 (
  echo.
  echo   The launcher exited with an error - screenshot this window.
  echo.
  pause
)
