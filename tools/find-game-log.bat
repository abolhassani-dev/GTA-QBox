@echo off
title Mars Community 2 - find game log
powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create((Get-Content -Raw -LiteralPath '%~dp0find-game-log.ps1')))"
echo.
pause
