@echo off
title PixelOS 17.2 QPR2 (r5x) - REAL-TIME FOREGROUND ^& BACKGROUND FULL-ACTIVITY MONITOR
color 0A
cls
echo ========================================================================================
echo   PIXELOS ANDROID 17.2 QPR2 (Realme 5s / r5x) - REAL-TIME FULL-ACTIVITY MONITOR
echo   - Shows ALL Foreground ^& Background Workers (1s Refresh, Zero Freeze, Zero Guesswork)
echo   - Covers: Cloud Build ^> Packaging ^> Live Byte-Level Download ^> SHA-256 ^> Kernel Gate
echo ========================================================================================
echo.

:wait_for_vm
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\resolve_live_vm.ps1"
set "RES_CODE=%ERRORLEVEL%"
if "%RES_CODE%"=="10" goto show_download_teardown
if not "%RES_CODE%"=="0" (
    timeout /t 3 >nul
    goto wait_for_vm
)

set "VM_IP="
set /p VM_IP=<"C:\r5x_pixelos17\current_vm_ip.txt"
if "%VM_IP%"=="" (
    timeout /t 2 >nul
    goto wait_for_vm
)

echo [Live Stream] Connecting to active cloud build on pixelos17-monster (%VM_IP%)...
ssh.exe -tt -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=QUIET -o ConnectTimeout=6 -o ServerAliveInterval=10 -o ServerAliveCountMax=2 -i "%USERPROFILE%\.ssh\gcp_pixelos_ed25519" ammar_gcp_pixelos@%VM_IP% "if tmux has-session -t pos17 2>/dev/null; then tmux attach -t pos17 -r; elif grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then exit 88; else exit 99; fi"
if "%ERRORLEVEL%"=="88" goto show_download_teardown
powershell.exe -NoProfile -Command "if ((Test-Path 'C:\r5x_pixelos17\build_finished.flag') -and ((Get-Content 'C:\r5x_pixelos17\build_finished.flag' -Raw).Trim() -eq 'COMPLETE')) { exit 0 }; $log = 'C:\r5x_pixelos17\live_orchestrator.log'; if ((Test-Path $log) -and ((Get-Content $log -Tail 25) -join \"`n\") -match '\[Monitor\] BUILD_COMPLETE_MARKER_SUCCESS detected!|Downloading .*\.zip|ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE') { exit 0 } else { exit 1 }"
if %ERRORLEVEL% EQU 0 goto show_download_teardown
timeout /t 2 >nul
goto wait_for_vm

:show_download_teardown
powershell.exe -NoProfile -Command "$log='C:\r5x_pixelos17\live_orchestrator.log'; $done=((Test-Path $log) -and (((Get-Content $log -Tail 8) -join \"`n\") -match 'ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE')); if (-not $done) { $active = Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'run_full_gcp_build_pipeline\.ps1|resume_monitor_and_teardown\.ps1' }; if (-not $active) { Start-Process -WindowStyle Hidden powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','C:\r5x_pixelos17\resume_monitor_and_teardown.ps1' } }"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\live_local_dashboard.ps1"
pause
