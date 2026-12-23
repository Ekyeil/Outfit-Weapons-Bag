@echo off
title Outfit-Weapons-Bag installer
if not exist "%~dp0Install.ps1" goto zip
if not exist "%~dp0mods\stream\addon" goto zip
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1" %*
set RESULT=%ERRORLEVEL%
echo.
if not defined OUTFIT_BAG_TEST pause
exit /b %RESULT%
:zip
echo.
echo  The other files of the mod are not here.
echo.
echo  You probably started this from inside the ZIP. Do this instead:
echo    1. Close this window.
echo    2. Right-click the ZIP and choose "Extract All".
echo    3. Open the new folder and double-click Install.cmd there.
echo.
if not defined OUTFIT_BAG_TEST pause
exit /b 1
