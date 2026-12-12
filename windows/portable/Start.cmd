@echo off
setlocal
set "P7=%ProgramFiles%\PowerShell\7\pwsh.exe"
if exist "%P7%" goto found
for %%A in (pwsh.exe) do set "P7=%%~$PATH:A"
if exist "%P7%" goto found
echo NetFloat requires Microsoft PowerShell 7.
echo Please install it from Microsoft Store, then try again.
pause
exit /b 1
:found
if /i "%~1"=="check" (
  "%P7%" -NoProfile -STA -File "%~dp0NetFloat.ps1" -Check
  exit /b
)
if /i "%~1"=="install" (
  "%P7%" -NoProfile -STA -File "%~dp0Install.ps1"
  if errorlevel 1 pause
  exit /b
)
start "" "%P7%" -NoProfile -STA -WindowStyle Hidden -File "%~dp0NetFloat.ps1"
