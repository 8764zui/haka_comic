@echo off
setlocal
rem Self-elevating build launcher: double-click this file.
rem Why: real ohpm needs SeCreateSymbolicLinkPrivilege, which only an elevated token has here.

net session >nul 2>&1
if %errorlevel%==0 goto elevated

echo Requesting administrator rights (click Yes on the UAC prompt)...
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" 2>nul
if errorlevel 1 (
  echo.
  echo Elevation was cancelled. Nothing was built.
  pause
)
exit /b

:elevated
cd /d "%~dp0.."
echo ============================================================
echo  haka_comic - OHOS build (arm64 then x64)
echo  workdir: %CD%
echo ============================================================
echo.

echo [1/2] arm64 (phone) .......................................
powershell -ExecutionPolicy Bypass -File "%~dp0build.ps1" -Platform ohos-arm64 -Clean
if errorlevel 1 (
  echo [1/2] arm64 FAILED - see .tooling\logs\build_ohos-arm64.log
) else (
  copy /y "ohos\entry\build\default\outputs\default\entry-default-unsigned.hap" ".tooling\out-arm64-unsigned.hap" >nul
  echo [1/2] saved to .tooling\out-arm64-unsigned.hap
)
echo.

echo [2/2] x86_64 (emulator) ...................................
powershell -ExecutionPolicy Bypass -File "%~dp0build.ps1" -Platform ohos-x64 -Clean
if errorlevel 1 (
  echo [2/2] x86_64 FAILED - see .tooling\logs\build_ohos-x64.log
) else (
  copy /y "ohos\entry\build\default\outputs\default\entry-default-unsigned.hap" ".tooling\out-x64-unsigned.hap" >nul
  echo [2/2] saved to .tooling\out-x64-unsigned.hap
)

echo.
echo ============================================================
echo  Done. Logs: .tooling\logs\build_ohos-arm64.log / build_ohos-x64.log
echo  Tell the agent it finished, it will read the logs.
echo ============================================================
pause
