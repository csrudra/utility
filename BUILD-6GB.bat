@echo off
rem ---------------------------------------------------------------------------
rem  Double-click this file. It builds the 6 GB / 16 GB edition of the harness
rem  and tells you where the executable is. No commands to type, no folders to
rem  find: everything is relative to this file.
rem
rem  Optional argument: BUILD-6GB.bat ccs03   (the other fork)
rem ---------------------------------------------------------------------------
setlocal EnableExtensions
title Build the 6 GB / 16 GB edition
cd /d "%~dp0"

echo.
echo  ================================================================
echo    6 GB / 16 GB edition  -  building victory.exe from source
echo  ================================================================
echo.
echo   What happens now: one community fork is downloaded at a fixed
echo   commit, 16 edits are applied to its source, and it is compiled.
echo   Expect 20 to 60 minutes. The window is not frozen - it is working.
echo.

set "TARGET=%~1"
if "%TARGET%"=="" set "TARGET=nvidia"
echo   Target: %TARGET%   ^(nvidia = VIctory-NVIDIA, the default^)
echo.

rem --- 1. Rust must exist before anything can be compiled --------------------
set "CARGO="
for /f "delims=" %%i in ('where cargo 2^>nul') do if not defined CARGO set "CARGO=%%i"
if not defined CARGO if exist "%USERPROFILE%\.cargo\bin\cargo.exe" set "CARGO=%USERPROFILE%\.cargo\bin\cargo.exe"
if not defined CARGO (
  echo   Rust is not installed, so there is nothing to compile with yet.
  echo.
  echo   The launcher window that opens next installs it for you:
  echo     1^) say yes when it offers to set up the toolchain
  echo     2^) close the launcher
  echo     3^) double-click this file again
  echo.
  pause
  call "%~dp0harness\START.cmd"
  exit /b 1
)
echo   Rust found: %CARGO%
echo.

rem --- 2. build, verify, and point config.json at the result ----------------
rem  -Install is what makes [1] PLAY use this binary instead of an older one.
rem  -Measured / -Lto are the two questions [12] asks and defaults to yes.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0harness\build-6gb.ps1" -Target %TARGET% -Measured -Lto -Install
if errorlevel 1 (
  echo.
  echo  ================================================================
  echo    BUILD FAILED - nothing was installed.
  echo  ================================================================
  echo.
  echo   The lines above say why: a source anchor that moved, no
  echo   internet, or a compile error. Copy the last screen into the
  echo   chat and it can be fixed; your previous build is untouched.
  echo.
  pause
  exit /b 1
)

rem --- 3. say exactly which file was produced, and what it claims to be -----
set "EXE=%~dp0harness\setup\%TARGET%-6gb\victory.exe"
echo.
echo  ================================================================
echo    DONE. The edition is this file:
echo.
echo      %EXE%
echo  ================================================================
if exist "%EXE%" (
  echo.
  echo   It is NOT the old harness\setup\victory.exe; nothing was
  echo   overwritten, and config.json now points at this build.
  echo.
  echo   What the binary itself prints:
  echo.
  "%EXE%" budget
  echo.
  echo   Next: double-click harness\START.cmd and choose [1] PLAY.
  echo   To prove it again later: run victory.exe budget on that file.
)
echo.
pause
