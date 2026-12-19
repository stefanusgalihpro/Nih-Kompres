@echo off
REM Pembungkus: jalankan skrip PowerShell yang sebenarnya.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_release.ps1"
pause
