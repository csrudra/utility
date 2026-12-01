@echo off
setlocal EnableExtensions
title Repair the 6 GB edition patch tables
cd /d "%~dp0"

echo.
echo  ================================================================
echo    Repair the 6 GB edition patch tables
echo  ================================================================
echo.
echo   The edition is a list of edits applied to someone else's source:
echo     build\6gb\nvidia\edits.json   must hold 17 edits
echo     build\6gb\ccs03\edits.json    must hold 20 edits
echo.
echo   If a build reported "table entries: 1" or "not usable", that
echo   file is not the one that ships. This restores it and proves it.
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0harness\repair-tables.ps1"
set "CODE=%ERRORLEVEL%"
echo.
if not "%CODE%"=="0" (
  echo   Repair did not finish cleanly - the window above says which table
  echo   and why. Screenshot it.
  echo.
  pause
  exit /b %CODE%
)
set /p GO=  Build now with BUILD-6GB.bat? (y/n)
if /i "%GO%"=="y" (
  call "%~dp0BUILD-6GB.bat"
) else (
  echo.
  echo   Done. Double-click BUILD-6GB.bat when you are ready.
)
echo.
pause
