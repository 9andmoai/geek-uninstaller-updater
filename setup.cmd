@echo off
if not exist "%~dp0setup.ps1" (
  echo Please extract the ZIP file first, then run setup.cmd again.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
echo.
pause
