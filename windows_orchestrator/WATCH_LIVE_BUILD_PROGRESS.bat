@echo off
title PixelOS 17 (r5x) - LIVE Cloud Build, Siso Progress, Download & Auto-Save Viewer
color 0A
cls
echo ================================================================================
echo   PIXELOS ANDROID 17 (Realme 5s / r5x) - LIVE END-TO-END BUILD SPECTATOR
echo   - Mode: Zero-Timeout Auto-IP-Sync + Read-only tmux live stream (-r)
echo   - Covers: VM Boot ^> Repo Sync ^> Core FP Gate ^> Siso Build ^> Download ^> Auto-Stop
echo ================================================================================
echo.

:wait_for_vm
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\resolve_live_vm.ps1"
set "RES_CODE=%ERRORLEVEL%"
if "%RES_CODE%"=="10" goto show_download_teardown
if not "%RES_CODE%"=="0" (
    timeout /t 4 >nul
    goto wait_for_vm
)

set "VM_IP="
set /p VM_IP=<"C:\r5x_pixelos17\current_vm_ip.txt"
if "%VM_IP%"=="" (
    timeout /t 3 >nul
    goto wait_for_vm
)

echo [Live Stream] Attaching read-only view to pixelos17-monster (%VM_IP%)...
ssh.exe -tt -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=QUIET -o ConnectTimeout=6 -o ServerAliveInterval=10 -o ServerAliveCountMax=2 -i "%USERPROFILE%\.ssh\gcp_pixelos_ed25519" ammar_gcp_pixelos@%VM_IP% "if tmux has-session -t pos17 2>/dev/null; then cat ~/credit_watchdog.status 2>/dev/null; sleep 1; tmux attach -t pos17 -r; elif grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then exit 0; else exit 99; fi"
powershell.exe -NoProfile -Command "if ((Test-Path 'C:\r5x_pixelos17\build_finished.flag') -and ((Get-Content 'C:\r5x_pixelos17\build_finished.flag' -Raw).Trim() -eq 'COMPLETE')) { exit 0 }; $log = 'C:\r5x_pixelos17\live_orchestrator.log'; if ((Test-Path $log) -and (Select-String -Path $log -Pattern '\[Monitor\] BUILD_COMPLETE_MARKER_SUCCESS detected!|ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE' -Quiet)) { exit 0 } else { exit 1 }"
if %ERRORLEVEL% EQU 0 goto show_download_teardown
timeout /t 3 >nul
goto wait_for_vm

:show_download_teardown
cls
echo ================================================================================
echo   CLOUD BUILD COMPLETE! STREAMING LIVE ROM DOWNLOAD, SHA-256 ^& VM AUTO-STOP...
echo ================================================================================
echo.
powershell.exe -NoProfile -Command "$log = 'C:\r5x_pixelos17\live_orchestrator.log'; if (Test-Path $log) { Get-Content $log -Tail 50 -Wait }"
pause
