@echo off
setlocal

set "MOD_NAME=factorio-game-time-display"
for %%I in ("%~dp0..") do set "REPO_DIR=%%~fI"
set "FACTORIO_DEV_DIR=%USERPROFILE%\factorio-dev"
set "MODS_DIR=%FACTORIO_DEV_DIR%\mods"
set "LINK_DIR=%MODS_DIR%\%MOD_NAME%"

if not exist "%REPO_DIR%\info.json" (
    echo ERROR: info.json was not found in the repository root.
    echo Run this script from the repository checkout.
    goto :failed
)

if not exist "%FACTORIO_DEV_DIR%\bin\x64\factorio.exe" (
    echo ERROR: Factorio development installation was not found:
    echo "%FACTORIO_DEV_DIR%"
    goto :failed
)

if not exist "%MODS_DIR%\" (
    echo ERROR: Factorio mods directory was not found:
    echo "%MODS_DIR%"
    goto :failed
)

if exist "%LINK_DIR%" (
    echo ERROR: The destination already exists:
    echo "%LINK_DIR%"
    echo.
    echo Remove or rename the existing directory or junction before running this script again.
    goto :failed
)

echo Creating Factorio development junction...
echo From: "%LINK_DIR%"
echo To:   "%REPO_DIR%"
echo.

mklink /J "%LINK_DIR%" "%REPO_DIR%"
if errorlevel 1 goto :failed

echo.
echo Game Time Display is now linked into factorio-dev.
goto :end

:failed
echo.
echo No changes were made.

:end
pause
